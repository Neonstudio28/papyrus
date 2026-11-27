import Foundation

enum MailService {
    // MARK: Folders

    static func folders(for account: MailAccount, password: String) async throws -> [MailFolder] {
        guard !password.isEmpty else { throw MailError.credentials }
        let client = IMAPClient(host: account.imapHost, port: UInt16(account.imapPort))
        defer { client.close() }
        try await client.open()
        try await client.login(user: account.username.isEmpty ? account.email : account.username, password: password)
        let mailboxes = try await client.listMailboxes()
        let folders = mailboxes
            .map { MailFolder(accountID: account.id, path: $0.name, name: display(path: $0.name), role: role(for: $0.name)) }
            .filter { !$0.name.isEmpty }
            .sorted { lhs, rhs in
                if lhs.role.sortIndex != rhs.role.sortIndex { return lhs.role.sortIndex < rhs.role.sortIndex }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }

        let counted = Array(folders.prefix(40))
        var stats: [String: IMAPClient.StatusCount] = [:]
        // One pipelined round trip. If the server dislikes batching we simply
        // publish folders without counts rather than risk a desynced socket.
        if let batch = try? await client.statusCounts(mailboxes: counted.map(\.path)) {
            stats = batch
        }

        return folders.map { folder in
            var copy = folder
            if let value = stats[folder.path] {
                copy.unread = value.unseen
                copy.total = value.total
            }
            return copy
        }
    }

    static func role(for path: String) -> FolderRole {
        let last = path
            .split(whereSeparator: { $0 == "/" || $0 == "." })
            .last
            .map(String.init)?
            .lowercased() ?? path.lowercased()
        switch last {
        case "inbox": return .inbox
        case "drafts", "draft": return .drafts
        case "sent", "sent items", "sent mail", "sent messages": return .sent
        case "archive", "archives", "all mail": return .archive
        case "trash", "deleted", "deleted items", "deleted messages", "bin": return .trash
        case "junk", "spam", "junk e-mail", "junk email", "bulk mail": return .spam
        default: return .custom
        }
    }

    static func display(path: String) -> String {
        let last = path
            .split(whereSeparator: { $0 == "/" || $0 == "." })
            .last
            .map(String.init) ?? path
        switch role(for: path) {
        case .inbox: return "Inbox"
        case .drafts: return "Drafts"
        case .sent: return "Sent"
        case .archive: return "Archive"
        case .trash: return "Trash"
        case .spam: return "Spam"
        case .custom: return last
        }
    }

    // MARK: Messages

    static func messages(
        for account: MailAccount,
        password: String,
        mailbox: String,
        limit: Int
    ) async throws -> [MailMessage] {
        guard !password.isEmpty else { throw MailError.credentials }
        let client = IMAPClient(host: account.imapHost, port: UInt16(account.imapPort))
        defer { client.close() }
        try await client.open()
        try await client.login(user: account.username.isEmpty ? account.email : account.username, password: password)

        let raw: [IMAPClient.RawMessage]
        do {
            raw = try await client.fetchHeaders(mailbox: mailbox, limit: limit, includeSnippet: true)
        } catch let error as MailError {
            // Retry without snippet fields only when the server refused that
            // fetch shape. Network failures already mean the connection is
            // unusable, and retrying them hides the real error.
            guard case .server = error else { throw error }
            raw = try await client.fetchHeaders(mailbox: mailbox, limit: limit, includeSnippet: false)
        }
        return raw.compactMap { message(from: $0, accountID: account.id, mailbox: mailbox) }
    }

    static func message(from raw: IMAPClient.RawMessage, accountID: UUID, mailbox: String) -> MailMessage? {
        guard let header = raw.header else { return nil }
        let fields = MIME.headers(from: header)
        let subject = MIME.headerValue("subject", in: fields) ?? "(no subject)"
        let from = AddressParser.parseList(MIME.headerValue("from", in: fields) ?? "").first
            ?? MailAddress(name: "", email: "unknown sender")
        let to = AddressParser.parseList(MIME.headerValue("to", in: fields) ?? "")
        let cc = AddressParser.parseList(MIME.headerValue("cc", in: fields) ?? "")
        let date = HeaderDate.parse(MIME.headerValue("date", in: fields)) ?? raw.internalDate ?? Date()
        let snippet = raw.snippet.map { MIME.snippet(from: $0, partHeaders: raw.snippetHeaders) } ?? ""
        let flags = raw.flags.map { $0.lowercased() }
        return MailMessage(
            accountID: accountID,
            folderPath: mailbox,
            uid: raw.uid,
            from: from,
            to: to,
            cc: cc,
            subject: subject,
            date: date,
            snippet: snippet,
            isUnread: !flags.contains("\\seen"),
            isFlagged: flags.contains("\\flagged"),
            size: raw.size
        )
    }

    // MARK: Body

    static func body(for account: MailAccount, password: String, mailbox: String, uid: Int) async throws -> (text: String, attachments: [MailAttachment]) {
        guard !password.isEmpty else { throw MailError.credentials }
        let client = IMAPClient(host: account.imapHost, port: UInt16(account.imapPort))
        defer { client.close() }
        try await client.open()
        try await client.login(user: account.username.isEmpty ? account.email : account.username, password: password)
        guard let data = try await client.fetchBody(mailbox: mailbox, uid: uid) else {
            throw MailError.parsing("The server did not return the message body.")
        }
        return MIME.parsedContent(from: data)
    }

    static func markRead(account: MailAccount, password: String, mailbox: String, uid: Int) async throws {
        guard !password.isEmpty else { throw MailError.credentials }
        let client = IMAPClient(host: account.imapHost, port: UInt16(account.imapPort))
        defer { client.close() }
        try await client.open()
        try await client.login(user: account.username.isEmpty ? account.email : account.username, password: password)
        try await client.markSeen(mailbox: mailbox, uid: uid)
    }

    // MARK: Message actions

    static func setFlag(
        account: MailAccount,
        password: String,
        mailbox: String,
        uid: Int,
        flag: String,
        enabled: Bool
    ) async throws {
        guard !password.isEmpty else { throw MailError.credentials }
        let client = IMAPClient(host: account.imapHost, port: UInt16(account.imapPort))
        defer { client.close() }
        try await client.open()
        try await client.login(user: account.username.isEmpty ? account.email : account.username, password: password)
        try await client.setFlag(mailbox: mailbox, uid: uid, flag: flag, enabled: enabled)
    }

    static func move(
        account: MailAccount,
        password: String,
        mailbox: String,
        uid: Int,
        destination: String
    ) async throws {
        guard !password.isEmpty else { throw MailError.credentials }
        let client = IMAPClient(host: account.imapHost, port: UInt16(account.imapPort))
        defer { client.close() }
        try await client.open()
        try await client.login(user: account.username.isEmpty ? account.email : account.username, password: password)
        try await client.move(mailbox: mailbox, uid: uid, to: destination)
    }

    static func deletePermanently(
        account: MailAccount,
        password: String,
        mailbox: String,
        uid: Int
    ) async throws {
        guard !password.isEmpty else { throw MailError.credentials }
        let client = IMAPClient(host: account.imapHost, port: UInt16(account.imapPort))
        defer { client.close() }
        try await client.open()
        try await client.login(user: account.username.isEmpty ? account.email : account.username, password: password)
        try await client.deletePermanently(mailbox: mailbox, uid: uid)
    }

    // MARK: Sending

    static func send(draft: Draft, account: MailAccount, password: String) async throws {
        guard !password.isEmpty else { throw MailError.credentials }
        guard !draft.allRecipients.isEmpty else {
            throw MailError.server("Add at least one recipient.")
        }
        let smtp = SMTPClient(host: account.smtpHost, port: UInt16(account.smtpPort))
        try await smtp.connect(
            username: account.username.isEmpty ? account.email : account.username,
            password: password
        )
        defer { smtp.close() }

        func cleanedAddress(_ raw: String) -> String? {
            guard let address = AddressParser.parseSingle(raw)?.email else { return nil }
            let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.contains("@"),
                  !trimmed.contains(where: { $0.isWhitespace || $0 == "<" || $0 == ">" || $0 == "," || $0 == ";" }) else {
                return nil
            }
            return trimmed
        }

        func cleanedList(_ raw: String) -> [String] {
            raw.split(whereSeparator: { $0 == "," || $0 == ";" })
                .map(String.init)
                .compactMap(cleanedAddress)
        }
        let recipients = cleanedList(draft.to)
        let cc = cleanedList(draft.cc)
        let bcc = cleanedList(draft.bcc)
        guard !(recipients + cc + bcc).isEmpty else {
            throw MailError.server("Add at least one valid email address.")
        }

        try await smtp.send(
            from: account.email,
            fromName: account.displayName,
            to: recipients,
            cc: cc,
            bcc: bcc,
            subject: draft.subject,
            body: draft.body,
            attachments: draft.attachments
        )
    }
}
