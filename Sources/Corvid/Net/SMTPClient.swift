import Foundation

final class SMTPClient {
    private let host: String
    private let port: UInt16
    private let queue = DispatchQueue(label: "app.corvid.smtp")
    private var connection: NWConnectionShim?
    private var buffer = Data()

    init(host: String, port: UInt16) {
        self.host = host
        self.port = port
    }

    func connect(username: String, password: String) async throws {
        let connection = try NWConnectionShim(host: host, port: port, queue: queue)
        self.connection = connection
        try await connection.start()

        let greeting = try await readResponse()
        guard greeting.hasPrefix("220") else { throw MailError.server(greeting) }

        let ehlo = try await command("EHLO corvid.local")
        guard ehlo.hasPrefix("250") else { throw MailError.server(ehlo) }

        let auth = try await command("AUTH LOGIN")
        if auth.hasPrefix("334") {
            _ = try await command(Data(username.utf8).base64EncodedString())
            let result = try await command(Data(password.utf8).base64EncodedString())
            guard result.hasPrefix("235") else { throw MailError.authentication(result) }
        } else if auth.hasPrefix("503") {
            // already authenticated
        } else {
            let plain = "\u{0}\(username)\u{0}\(password)"
            let result = try await command("AUTH PLAIN \(Data(plain.utf8).base64EncodedString())")
            guard result.hasPrefix("235") else { throw MailError.authentication(result) }
        }
    }

    func send(
        from rawFrom: String,
        fromName: String,
        to: [String],
        cc: [String],
        bcc: [String],
        subject: String,
        body: String,
        attachments: [DraftAttachment]
    ) async throws {
        func headerSafe(_ value: String) -> String {
            value
                .replacingOccurrences(of: "\r", with: " ")
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespaces)
        }

        func isSafeAddress(_ value: String) -> Bool {
            value.contains("@") && !value.contains(where: {
                $0.isWhitespace || $0 == "<" || $0 == ">" || $0 == "," || $0 == ";"
            })
        }

        let senderAddress = headerSafe(rawFrom)
        guard isSafeAddress(senderAddress) else {
            throw MailError.server("The sender address on this account is not a valid email address.")
        }

        let sender = try await command("MAIL FROM:<\(senderAddress)>")
        guard sender.hasPrefix("250") else { throw MailError.server(sender) }

        for recipient in to + cc + bcc {
            let address = headerSafe(recipient)
            guard isSafeAddress(address) else {
                throw MailError.server("\(address) is not a valid email address.")
            }
            let response = try await command("RCPT TO:<\(address)>")
            guard response.hasPrefix("250") || response.hasPrefix("251") else {
                throw MailError.server("\(address) was rejected — \(response)")
            }
        }

        let data = try await command("DATA")
        guard data.hasPrefix("354") else { throw MailError.server(data) }

        let message = buildMessage(
            from: senderAddress,
            fromName: fromName,
            to: to,
            cc: cc,
            subject: subject,
            body: body,
            attachments: attachments
        )
        let stuffed = message
            .components(separatedBy: "\r\n")
            .map { $0.hasPrefix(".") ? "." + $0 : $0 }
            .joined(separator: "\r\n")
        try await write(stuffed + "\r\n.\r\n")
        let result = try await readResponse()
        guard result.hasPrefix("250") else { throw MailError.server(result) }
        _ = try? await command("QUIT")
    }

    func close() {
        connection?.cancel()
        connection = nil
        buffer.removeAll()
    }

    deinit {
        connection?.cancel()
    }

    // MARK: Message

    private func buildMessage(
        from: String,
        fromName: String,
        to: [String],
        cc: [String],
        subject: String,
        body: String,
        attachments: [DraftAttachment]
    ) -> String {
        func sanitizedHeader(_ value: String) -> String {
            value
                .replacingOccurrences(of: "\r", with: " ")
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespaces)
        }

        let displayName = sanitizedHeader(fromName)
        let fromHeader = displayName.isEmpty ? from : "\(encodeHeader(displayName)) <\(from)>"
        let domain = from.split(separator: "@").last.map(String.init) ?? "corvid.local"
        let safeSubject = sanitizedHeader(subject)
        let alternativeBoundary = "corvid-alt-\(UUID().uuidString.lowercased())"
        let mixedBoundary = "corvid-mixed-\(UUID().uuidString.lowercased())"
        let normalizedBody = body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")

        var lines: [String] = []
        lines.append("From: \(fromHeader)")
        lines.append("To: \(to.joined(separator: ", "))")
        if !cc.isEmpty { lines.append("Cc: \(cc.joined(separator: ", "))") }
        lines.append("Subject: \(encodeHeader(safeSubject))")
        lines.append("Date: \(Self.rfc2822Date(Date()))")
        lines.append("Message-ID: <\(UUID().uuidString.lowercased())@\(domain)>")
        lines.append("MIME-Version: 1.0")

        if attachments.isEmpty {
            lines.append("Content-Type: multipart/alternative; boundary=\"\(alternativeBoundary)\"")
        } else {
            lines.append("Content-Type: multipart/mixed; boundary=\"\(mixedBoundary)\"")
            lines.append("")
            lines.append("--\(mixedBoundary)")
            lines.append("Content-Type: multipart/alternative; boundary=\"\(alternativeBoundary)\"")
        }

        lines.append("")
        lines.append("--\(alternativeBoundary)")
        lines.append("Content-Type: text/plain; charset=utf-8")
        lines.append("Content-Transfer-Encoding: 8bit")
        lines.append("")
        lines.append(normalizedBody)
        lines.append("--\(alternativeBoundary)")
        lines.append("Content-Type: text/html; charset=utf-8")
        lines.append("Content-Transfer-Encoding: 8bit")
        lines.append("")
        lines.append(htmlBody(from: normalizedBody))
        lines.append("--\(alternativeBoundary)--")

        for attachment in attachments {
            let cleanedName = sanitizedHeader(attachment.filename).isEmpty ? "attachment" : sanitizedHeader(attachment.filename)
            let safeName = cleanedName
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            let type = attachment.contentType.isEmpty ? "application/octet-stream" : attachment.contentType
            lines.append("")
            lines.append("--\(mixedBoundary)")
            lines.append("Content-Type: \(type); name=\"\(safeName)\"")
            lines.append("Content-Transfer-Encoding: base64")
            lines.append("Content-Disposition: attachment; filename=\"\(safeName)\"")
            lines.append("")
            lines.append(contentsOf: wrappedBase64(attachment.data))
        }
        if !attachments.isEmpty {
            lines.append("")
            lines.append("--\(mixedBoundary)--")
        }
        return lines.joined(separator: "\r\n")
    }

    private func wrappedBase64(_ data: Data) -> [String] {
        let encoded = data.base64EncodedString()
        guard !encoded.isEmpty else { return [] }
        var lines: [String] = []
        var index = encoded.startIndex
        while index < encoded.endIndex {
            let end = encoded.index(index, offsetBy: 76, limitedBy: encoded.endIndex) ?? encoded.endIndex
            lines.append(String(encoded[index..<end]))
            index = end
        }
        return lines
    }

    private func htmlBody(from text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\r\n", with: "<br>")
        return "<div style=\"font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif;font-size:14px;line-height:1.55;color:#1c1c1e\">\(escaped)</div>"
    }

    private func encodeHeader(_ value: String) -> String {
        guard value.contains(where: { !$0.isASCII }) else { return value }
        return "=?UTF-8?B?\(Data(value.utf8).base64EncodedString())?="
    }

    static func rfc2822Date(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
        return formatter.string(from: date)
    }

    // MARK: Transport

    private func write(_ text: String) async throws {
        guard let connection else { throw MailError.network("Not connected") }
        try await connection.send(Data(text.utf8))
    }

    private func command(_ line: String) async throws -> String {
        try await write(line + "\r\n")
        return try await readResponse()
    }

    private func readResponse() async throws -> String {
        while true {
            while let range = buffer.firstRange(of: Data("\r\n".utf8)) {
                let lineData = buffer.subdata(in: buffer.startIndex..<range.lowerBound)
                buffer.removeSubrange(buffer.startIndex..<range.upperBound)
                let line = String(decoding: lineData, as: UTF8.self)
                if line.count >= 4 {
                    let code = line.prefix(3)
                    let separator = line[line.index(line.startIndex, offsetBy: 3)]
                    if code.allSatisfy(\.isNumber), separator == " " {
                        return line
                    }
                }
            }
            guard let connection else { throw MailError.network("Not connected") }
            let chunk = try await connection.receive()
            if chunk.isEmpty { throw MailError.network("The server closed the connection") }
            buffer.append(chunk)
        }
    }
}
