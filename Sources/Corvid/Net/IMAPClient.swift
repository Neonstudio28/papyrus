import Foundation

enum MailError: LocalizedError {
    case network(String)
    case server(String)
    case authentication(String)
    case parsing(String)
    case credentials
    case notConfigured(String)

    var errorDescription: String? {
        switch self {
        case .network(let message): return "Network error — \(message)"
        case .server(let message): return message
        case .authentication(let message): return "Sign-in failed — \(message)"
        case .parsing(let message): return "Unreadable server response — \(message)"
        case .credentials: return "No password is stored for this account."
        case .notConfigured(let message): return message
        }
    }
}

// MARK: - IMAP tokens

enum IMAPToken: Equatable {
    case atom(String)
    case string(String)
    case literal(Data)
    case list([IMAPToken])

    var atomValue: String? {
        if case .atom(let value) = self { return value }
        return nil
    }

    var textValue: String? {
        switch self {
        case .atom(let value): return value
        case .string(let value): return value
        case .literal(let data): return String(decoding: data, as: UTF8.self)
        case .list: return nil
        }
    }

    var intValue: Int? {
        textValue.flatMap { Int($0) }
    }
}

/// Streams IMAP responses into statements of tokens, including literal blocks.
final class IMAPTokenStream {
    private let bytes: [UInt8]
    private var index: Int = 0

    init(_ data: Data) {
        bytes = [UInt8](data)
    }

    func nextStatement() -> [IMAPToken]? {
        var tokens: [IMAPToken] = []
        while index < bytes.count {
            let byte = bytes[index]
            if byte == 13 || byte == 10 {
                index += 1
                if !tokens.isEmpty { return tokens }
                continue
            }
            if byte == 32 { index += 1; continue }
            if byte == 40 {
                index += 1
                tokens.append(.list(parseList()))
                continue
            }
            if byte == 34 {
                index += 1
                tokens.append(.string(parseQuoted()))
                continue
            }
            if byte == 123, let literal = parseLiteral() {
                tokens.append(.literal(literal))
                continue
            }
            let start = index
            tokens.append(.atom(parseAtom()))
            if index == start { index += 1 }  // never spin on an unreadable byte
        }
        return tokens.isEmpty ? nil : tokens
    }

    private func parseList() -> [IMAPToken] {
        var tokens: [IMAPToken] = []
        while index < bytes.count {
            let byte = bytes[index]
            if byte == 41 { index += 1; return tokens }
            if byte == 13 || byte == 10 || byte == 32 { index += 1; continue }
            if byte == 40 {
                index += 1
                tokens.append(.list(parseList()))
                continue
            }
            if byte == 34 {
                index += 1
                tokens.append(.string(parseQuoted()))
                continue
            }
            if byte == 123, let literal = parseLiteral() {
                tokens.append(.literal(literal))
                continue
            }
            let start = index
            tokens.append(.atom(parseAtom()))
            if index == start { index += 1 }  // never spin on an unreadable byte
        }
        return tokens
    }

    private func parseAtom() -> String {
        var raw: [UInt8] = []
        while index < bytes.count {
            let byte = bytes[index]
            if byte == 32 || byte == 13 || byte == 10 || byte == 40 || byte == 41 || byte == 34 || byte == 123 { break }
            raw.append(byte)
            index += 1
        }
        return String(decoding: raw, as: UTF8.self)
    }

    private func parseQuoted() -> String {
        var raw: [UInt8] = []
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            if byte == 92, index < bytes.count {
                raw.append(bytes[index])
                index += 1
                continue
            }
            if byte == 34 { break }
            raw.append(byte)
        }
        return String(decoding: raw, as: UTF8.self)
    }

    private func parseLiteral() -> Data? {
        var cursor = index + 1
        var digits = ""
        while cursor < bytes.count, bytes[cursor] >= 48, bytes[cursor] <= 57 {
            digits.append(Character(UnicodeScalar(bytes[cursor])))
            cursor += 1
        }
        guard cursor < bytes.count, bytes[cursor] == 125, let count = Int(digits) else { return nil }
        cursor += 1
        if cursor < bytes.count, bytes[cursor] == 13 { cursor += 1 }
        if cursor < bytes.count, bytes[cursor] == 10 { cursor += 1 }
        guard cursor + count <= bytes.count else { return nil }
        let literal = Data(bytes[cursor..<(cursor + count)])
        index = cursor + count
        return literal
    }
}

// MARK: - IMAP client

final class IMAPClient {
    private let makeTransport: () throws -> MailTransport
    private var connection: MailTransport?
    private var buffer = Data()
    private var tagSalt = "aaaaa"
    private var tagCounter = 0
    private var isOpen = false

    struct Reply {
        var untagged: Data
        var status: String
    }

    init(host: String, port: UInt16 = 993) {
        let queue = DispatchQueue(label: "app.corvid.imap")
        makeTransport = { try NWConnectionShim(host: host, port: port, queue: queue) }
    }

    /// Test entry point: run the protocol over a supplied transport.
    init(transport: MailTransport) {
        makeTransport = { transport }
    }

    // MARK: Connection

    func open() async throws {
        guard !isOpen else { return }
        let connection = try makeTransport()
        try await connection.start()
        self.connection = connection
        tagSalt = String((0..<6).map { _ in "abcdefghijklmnopqrstuvwxyz".randomElement() ?? "a" })
        try await readGreeting()
        isOpen = true
    }

    func close() {
        isOpen = false
        connection?.cancel()
        connection = nil
        buffer.removeAll()
    }

    deinit {
        connection?.cancel()
    }

    private func write(_ text: String) async throws {
        guard let connection else { throw MailError.network("Not connected") }
        try await connection.send(Data(text.utf8))
    }

    private func receive() async throws -> Data {
        guard let connection else { throw MailError.network("Not connected") }
        let chunk = try await connection.receive()
        if chunk.isEmpty { throw MailError.network("The server closed the connection") }
        return chunk
    }

    private func readGreeting() async throws {
        while true {
            if let range = buffer.firstRange(of: Data("\r\n".utf8)) {
                let line = String(decoding: buffer[buffer.startIndex..<range.lowerBound], as: UTF8.self)
                buffer.removeSubrange(buffer.startIndex..<range.upperBound)
                if line.hasPrefix("* OK") || line.hasPrefix("* PREAUTH") { return }
                if line.hasPrefix("* BYE") { throw MailError.server(line) }
                continue
            }
            buffer.append(try await receive())
        }
    }

    // MARK: Commands

    /// The tagged completion line starts the reply (LOGIN, NOOP, any NO or BAD,
    /// where servers send no untagged data) or follows the CRLF that ends the
    /// last untagged line. Both shapes must match or the read blocks forever.
    private func taggedLine(_ tag: String, scanFrom: Data.Index? = nil) -> Range<Data.Index>? {
        let marker = Data("\(tag) ".utf8)
        if buffer.starts(with: marker) {
            return buffer.startIndex..<(buffer.startIndex + marker.count)
        }
        let completionMarker = Data("\r\n".utf8) + marker
        let lowerBound = scanFrom ?? buffer.startIndex
        guard lowerBound < buffer.endIndex,
              let found = buffer[lowerBound...].firstRange(of: completionMarker) else { return nil }
        return (found.lowerBound + 2)..<found.upperBound
    }

    @discardableResult
    func run(_ command: String) async throws -> Reply {
        tagCounter += 1
        let tag = "\(tagSalt)\(String(format: "%04d", tagCounter))"
        try await write("\(tag) \(command)\r\n")

        // Large FETCH replies arrive in many small chunks. Searching the whole
        // accumulated response after every chunk is quadratic, so keep scanning
        // only the new tail plus enough overlap to catch a marker split across
        // two network reads.
        let completionMarker = Data("\r\n\(tag) ".utf8)
        var scannedByteCount = 0

        while true {
            let scanStartDistance = max(0, scannedByteCount - completionMarker.count + 1)
            let scanStart = buffer.index(buffer.startIndex, offsetBy: min(buffer.count, scanStartDistance))
            if let marker = taggedLine(tag, scanFrom: scanStart),
               let lineEnd = buffer[marker.upperBound...].firstRange(of: Data("\r\n".utf8)) {
                let status = String(decoding: buffer[marker.upperBound..<lineEnd.lowerBound], as: UTF8.self)
                let untagged = buffer.subdata(in: buffer.startIndex..<marker.lowerBound)
                buffer.removeSubrange(buffer.startIndex..<lineEnd.upperBound)
                return Reply(untagged: untagged, status: status)
            }
            let countBeforeRead = buffer.count
            buffer.append(try await receive())
            scannedByteCount = countBeforeRead
        }
    }

    @discardableResult
    private func runChecked(_ command: String, action: String) async throws -> Reply {
        let reply = try await run(command)
        guard reply.status.uppercased().hasPrefix("OK") else {
            throw MailError.server("\(action) — \(reply.status)")
        }
        return reply
    }

    func login(user: String, password: String) async throws {
        let reply = try await run("LOGIN \(IMAPClient.quote(user)) \(IMAPClient.quote(password))")
        guard reply.status.uppercased().hasPrefix("OK") else {
            throw MailError.authentication(reply.status)
        }
    }

    struct MailboxInfo {
        var name: String
        var flags: [String]
    }

    func listMailboxes() async throws -> [MailboxInfo] {
        let reply = try await runChecked("LIST \"\" \"*\"", action: "Could not list mailboxes")
        var results: [MailboxInfo] = []
        let stream = IMAPTokenStream(reply.untagged)
        while let tokens = stream.nextStatement() {
            guard tokens.count >= 5,
                  tokens[0].atomValue == "*",
                  tokens[1].atomValue?.uppercased() == "LIST" else { continue }
            var flags: [String] = []
            if case .list(let flagTokens) = tokens[2] {
                flags = flagTokens.compactMap { $0.atomValue }
            }
            guard let name = tokens[4].textValue, !name.isEmpty else { continue }
            results.append(MailboxInfo(name: name, flags: flags))
        }
        return results
    }

    func select(mailbox: String) async throws -> Int {
        let reply = try await runChecked("SELECT \(IMAPClient.quote(mailbox))", action: "Could not open \(mailbox)")
        var exists = 0
        let stream = IMAPTokenStream(reply.untagged)
        while let tokens = stream.nextStatement() {
            if tokens.count >= 3, tokens[0].atomValue == "*", tokens[2].atomValue?.uppercased() == "EXISTS",
               let count = tokens[1].intValue {
                exists = count
            }
        }
        return exists
    }

    struct RawMessage {
        var uid: Int
        var flags: [String]
        var internalDate: Date?
        var size: Int
        var header: Data?
        var snippet: Data?
        var snippetHeaders: Data?
    }

    func fetchHeaders(mailbox: String, limit: Int, includeSnippet: Bool) async throws -> [RawMessage] {
        let exists = try await select(mailbox: mailbox)
        guard exists > 0 else { return [] }
        let start = max(1, exists - limit + 1)
        var fields = "UID FLAGS INTERNALDATE RFC822.SIZE BODY.PEEK[HEADER]"
        // The preview is a partial body fetch, so the part's own MIME headers
        // travel with it; without them a quoted-printable part decodes as
        // literal text and the list shows =E2=80=94 instead of an em dash.
        if includeSnippet { fields += " BODY.PEEK[1.MIME] BODY.PEEK[1]<0.420>" }
        let reply = try await runChecked(
            "FETCH \(start):* (\(fields))",
            action: "Could not fetch messages"
        )
        return parseFetch(reply.untagged)
    }

    func fetchBody(mailbox: String, uid: Int) async throws -> Data? {
        _ = try await select(mailbox: mailbox)
        let reply = try await runChecked("UID FETCH \(uid) (BODY.PEEK[])", action: "Could not fetch this message")
        let stream = IMAPTokenStream(reply.untagged)
        while let tokens = stream.nextStatement() {
            guard tokens.count >= 4,
                  tokens[0].atomValue == "*",
                  tokens[2].atomValue?.uppercased() == "FETCH",
                  case .list(let items) = tokens[3] else { continue }
            var cursor = 0
            while cursor + 1 < items.count {
                let key = items[cursor].atomValue ?? ""
                if key.hasPrefix("BODY[") , case .literal(let data) = items[cursor + 1] {
                    return data
                }
                cursor += 2
            }
        }
        return nil
    }

    func markSeen(mailbox: String, uid: Int) async throws {
        _ = try await select(mailbox: mailbox)
        try await runChecked("UID STORE \(uid) +FLAGS (\\Seen)", action: "Could not mark message read")
    }

    func setFlag(mailbox: String, uid: Int, flag: String, enabled: Bool) async throws {
        _ = try await select(mailbox: mailbox)
        let operation = enabled ? "+FLAGS" : "-FLAGS"
        try await runChecked(
            "UID STORE \(uid) \(operation) (\(flag))",
            action: "Could not update this message"
        )
    }

    func status(mailbox: String) async throws -> (messages: Int, unseen: Int)? {
        let reply = try await run("STATUS \(IMAPClient.quote(mailbox)) (MESSAGES UNSEEN)")
        guard reply.status.uppercased().hasPrefix("OK") else { return nil }
        let stream = IMAPTokenStream(reply.untagged)
        while let tokens = stream.nextStatement() {
            guard tokens.count >= 3,
                  tokens[0].atomValue == "*",
                  tokens[1].atomValue?.uppercased() == "STATUS",
                  let last = tokens.last,
                  case .list(let values) = last else { continue }
            var messages = 0
            var unseen = 0
            var index = 0
            while index + 1 < values.count {
                switch values[index].atomValue?.uppercased() {
                case "MESSAGES": messages = values[index + 1].intValue ?? 0
                case "UNSEEN": unseen = values[index + 1].intValue ?? 0
                default: break
                }
                index += 2
            }
            return (messages, unseen)
        }
        return nil
    }

    private var cachedCapabilities: Set<String>?

    /// Server capabilities, fetched once per connection, so the destructive
    /// fallbacks can refuse to expunge messages they do not own.
    func capabilities() async throws -> Set<String> {
        if let cachedCapabilities { return cachedCapabilities }
        let reply = try await run("CAPABILITY")
        guard reply.status.uppercased().hasPrefix("OK") else { return [] }
        var values: Set<String> = []
        let stream = IMAPTokenStream(reply.untagged)
        while let tokens = stream.nextStatement() {
            guard tokens.count >= 3,
                  tokens[0].atomValue == "*",
                  tokens[1].atomValue?.uppercased() == "CAPABILITY" else { continue }
            for token in tokens.dropFirst(2) {
                if let atom = token.atomValue {
                    values.insert(atom.uppercased())
                }
            }
        }
        cachedCapabilities = values
        return values
    }

    func move(mailbox: String, uid: Int, to destination: String) async throws {
        _ = try await select(mailbox: mailbox)
        let quoted = IMAPClient.quote(destination)

        let moveReply = try await run("UID MOVE \(uid) \(quoted)")
        if moveReply.status.uppercased().hasPrefix("OK") { return }

        // Never fall back to a bare EXPUNGE: it removes every \Deleted message
        // in the mailbox, not just this UID. Without UIDPLUS we refuse instead.
        guard try await capabilities().contains("UIDPLUS") else {
            throw MailError.server("This mail server cannot move a single message safely (no UIDPLUS support). Nothing was changed.")
        }

        try await runChecked("UID COPY \(uid) \(quoted)", action: "Could not move this message")
        try await runChecked("UID STORE \(uid) +FLAGS (\\Deleted)", action: "Could not move this message")
        let expunge = try await run("UID EXPUNGE \(uid)")
        guard expunge.status.uppercased().hasPrefix("OK") else {
            _ = try? await run("UID STORE \(uid) -FLAGS (\\Deleted)")
            throw MailError.server("The server refused a single-message expunge. The message was restored and nothing else was touched.")
        }
    }

    func deletePermanently(mailbox: String, uid: Int) async throws {
        _ = try await select(mailbox: mailbox)
        guard try await capabilities().contains("UIDPLUS") else {
            throw MailError.server("This mail server cannot delete a single message safely (no UIDPLUS support). Nothing was changed.")
        }
        try await runChecked("UID STORE \(uid) +FLAGS (\\Deleted)", action: "Could not delete this message")
        let expunge = try await run("UID EXPUNGE \(uid)")
        guard expunge.status.uppercased().hasPrefix("OK") else {
            _ = try? await run("UID STORE \(uid) -FLAGS (\\Deleted)")
            throw MailError.server("The server refused a single-message expunge. The message was restored and nothing else was touched.")
        }
    }

    struct StatusCount {
        var total: Int
        var unseen: Int
    }

    /// Pipelines one STATUS per mailbox on a single connection and returns the
    /// untagged reports keyed by mailbox path. One round trip, not N.
    func statusCounts(mailboxes: [String]) async throws -> [String: StatusCount] {
        guard !mailboxes.isEmpty else { return [:] }

        var tags: [String] = []
        for mailbox in mailboxes {
            tagCounter += 1
            let tag = "\(tagSalt)\(String(format: "%04d", tagCounter))"
            tags.append(tag)
            try await write("\(tag) STATUS \(IMAPClient.quote(mailbox)) (MESSAGES UNSEEN)\r\n")
        }

        var collected = buffer
        buffer.removeAll()
        let markers = tags.map { Data("\r\n\($0) ".utf8) }
        while !markers.allSatisfy({ collected.firstRange(of: $0) != nil }) {
            let chunk = try await receive()
            if chunk.isEmpty { break }
            collected.append(chunk)
        }

        // Keep bytes after the final tagged completion for the next command.
        if let lastTag = tags.last,
           let marker = collected.firstRange(of: Data("\r\n\(lastTag) ".utf8)),
           let lineEnd = collected[marker.upperBound...].firstRange(of: Data("\r\n".utf8)) {
            buffer.append(collected[lineEnd.upperBound...])
            collected.removeSubrange(lineEnd.upperBound...)
        }

        return IMAPClient.parseStatusCounts(collected)
    }

    /// Parses the untagged `* STATUS` reports from a pipelined response.
    static func parseStatusCounts(_ data: Data) -> [String: StatusCount] {
        var result: [String: StatusCount] = [:]
        let stream = IMAPTokenStream(data)
        while let tokens = stream.nextStatement() {
            guard tokens.count >= 3,
                  tokens[0].atomValue == "*",
                  tokens[1].atomValue?.uppercased() == "STATUS",
                  let mailbox = tokens[2].textValue ?? tokens[2].atomValue,
                  let last = tokens.last,
                  case .list(let values) = last else { continue }
            var total = 0
            var unseen = 0
            var index = 0
            while index + 1 < values.count {
                switch values[index].atomValue?.uppercased() {
                case "MESSAGES": total = values[index + 1].intValue ?? 0
                case "UNSEEN": unseen = values[index + 1].intValue ?? 0
                default: break
                }
                index += 2
            }
            result[mailbox] = StatusCount(total: total, unseen: unseen)
        }
        return result
    }

    func logout() {
        Task { try? await write("c0001 LOGOUT\r\n") }
        close()
    }

    // MARK: Parsing

    private func parseFetch(_ data: Data) -> [RawMessage] {
        var results: [RawMessage] = []
        let stream = IMAPTokenStream(data)
        while let tokens = stream.nextStatement() {
            guard tokens.count >= 4,
                  tokens[0].atomValue == "*",
                  tokens[2].atomValue?.uppercased() == "FETCH",
                  case .list(let items) = tokens[3] else { continue }

            var message = RawMessage(uid: 0, flags: [], internalDate: nil, size: 0, header: nil, snippet: nil, snippetHeaders: nil)
            var cursor = 0
            while cursor + 1 < items.count {
                let key = (items[cursor].atomValue ?? "").uppercased()
                let value = items[cursor + 1]
                switch key {
                case "UID":
                    message.uid = value.intValue ?? 0
                case "FLAGS":
                    if case .list(let flagTokens) = value {
                        message.flags = flagTokens.compactMap { $0.atomValue }
                    }
                case "INTERNALDATE":
                    if let raw = value.textValue { message.internalDate = IMAPClient.parseInternalDate(raw) }
                case "RFC822.SIZE":
                    message.size = value.intValue ?? 0
                default:
                    if key.hasPrefix("BODY[HEADER") || key == "RFC822.HEADER" {
                        if case .literal(let literal) = value { message.header = literal }
                    } else if key.hasPrefix("BODY[1.MIME") {
                        if case .literal(let literal) = value { message.snippetHeaders = literal }
                    } else if key.hasPrefix("BODY[1]") {
                        if case .literal(let literal) = value { message.snippet = literal }
                    }
                }
                cursor += 2
            }
            if message.uid > 0 { results.append(message) }
        }
        return results
    }

    static func parseInternalDate(_ raw: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "d-MMM-yyyy HH:mm:ss Z"
        return formatter.date(from: raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
    }

    static func quote(_ value: String) -> String {
        var escaped = value.replacingOccurrences(of: "\\", with: "\\\\")
        escaped = escaped.replacingOccurrences(of: "\"", with: "\\\"")
        escaped = escaped.replacingOccurrences(of: "\r", with: " ")
        escaped = escaped.replacingOccurrences(of: "\n", with: " ")
        return "\"\(escaped)\""
    }
}
