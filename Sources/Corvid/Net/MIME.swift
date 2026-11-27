import Foundation

// MARK: - MIME decoding

enum MIME {
    struct Part {
        var type: String
        var text: String
    }

    private struct LeafPart {
        var headers: [String: String]
        var body: Data
        var media: String
        var typeParameters: [String: String]
        var disposition: String
        var dispositionParameters: [String: String]
    }

    static func plainText(from data: Data) -> String {
        let parts = leafParts(data)
        if let plain = parts.first(where: {
            $0.type == "text/plain" && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) {
            return clean(plain.text)
        }
        if let html = parts.first(where: { $0.type == "text/html" }) {
            return htmlToText(html.text)
        }
        if let first = parts.first {
            return clean(first.text)
        }
        return ""
    }

    /// A one-line preview from a partial body fetch. `partHeaders` is the
    /// `BODY[1.MIME]` literal that travels with the preview, so the part's
    /// transfer encoding and charset are known instead of guessed.
    static func snippet(from data: Data, partHeaders: Data?) -> String {
        var payload = data
        if let partHeaders, !partHeaders.isEmpty {
            payload = partHeaders + Data("\r\n\r\n".utf8) + data
        }
        let text = plainText(from: payload)
        let collapsed = text
            .replacingOccurrences(of: "\r", with: "\n")
            .split(whereSeparator: { $0 == "\n" || $0 == " " || $0 == "\t" })
            .joined(separator: " ")
        guard !collapsed.isEmpty else { return "" }
        return String(collapsed.prefix(180))
    }

    static func headerValue(_ name: String, in headers: [String: String]) -> String? {
        headers[name.lowercased()].map { decodeHeader($0) }
    }

    static func headers(from data: Data) -> [String: String] {
        let text = decodeString(data, charset: nil)
        var result: [String: String] = [:]
        var currentKey: String?
        var currentValue = ""

        func flush() {
            guard let key = currentKey else { return }
            let value = currentValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if result[key] == nil { result[key] = value }
            currentKey = nil
            currentValue = ""
        }

        for rawLine in text.components(separatedBy: "\n") {
            let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
            if line.isEmpty { flush(); break }
            if line.first == " " || line.first == "\t" {
                currentValue += " " + line.trimmingCharacters(in: .whitespaces)
                continue
            }
            if let colon = line.firstIndex(of: ":") {
                flush()
                currentKey = String(line[line.startIndex..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
                currentValue = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            }
        }
        flush()
        return result
    }

    static func decodeHeader(_ value: String) -> String {
        guard value.contains("=?") else { return value }
        let pattern = "=\\?([^?\\s]+)\\?([BbQq])\\?([^?]*)\\?="
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return value }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        let matches = regex.matches(in: value, range: range)
        guard !matches.isEmpty else { return value }

        var output = ""
        var cursor = value.startIndex
        for match in matches {
            guard let matchRange = Range(match.range, in: value) else { continue }
            let separator = value[cursor..<matchRange.lowerBound]
            output += separator.replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " ")
            let charset = Range(match.range(at: 1), in: value).map { String(value[$0]) } ?? "utf-8"
            let encoding = Range(match.range(at: 2), in: value).map { String(value[$0]).lowercased() } ?? "b"
            let payload = Range(match.range(at: 3), in: value).map { String(value[$0]) } ?? ""

            var data: Data?
            if encoding == "b" {
                data = Data(base64Encoded: payload, options: .ignoreUnknownCharacters)
            } else {
                data = decodeQuotedPrintableText(payload)
            }
            if let data {
                output += decodeString(data, charset: charset)
            }
            cursor = matchRange.upperBound
        }
        if cursor < value.endIndex {
            output += String(value[cursor...])
        }
        return output
    }

    static func decodeString(_ data: Data, charset: String?) -> String {
        if let charset, let encoding = encoding(for: charset), let text = String(data: data, encoding: encoding) {
            return text
        }
        if let text = String(data: data, encoding: .utf8) { return text }
        if let text = String(data: data, encoding: .windowsCP1252) { return text }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }

    static func encoding(for charset: String) -> String.Encoding? {
        let cleaned = charset
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"' ;"))
            .lowercased()
        if cleaned.isEmpty { return nil }
        if cleaned == "utf-8" || cleaned == "utf8" { return .utf8 }
        if cleaned == "us-ascii" || cleaned == "ascii" { return .ascii }
        let cfEncoding = CFStringConvertIANACharSetNameToEncoding(cleaned as CFString)
        guard cfEncoding != kCFStringEncodingInvalidId else { return nil }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEncoding))
    }

    // MARK: Parts

    private static func leafParts(_ data: Data) -> [Part] {
        collectLeafParts(data).compactMap { part in
            guard part.media.isEmpty || part.media.hasPrefix("text/") else { return nil }
            let text = decodeBody(
                part.body,
                encoding: part.headers["content-transfer-encoding"] ?? "",
                charset: part.typeParameters["charset"]
            )
            return Part(type: part.media.isEmpty ? "text/plain" : part.media, text: text)
        }
    }

    private static func collectLeafParts(_ data: Data) -> [LeafPart] {
        let (headers, body) = split(data)
        let contentType = headers["content-type"] ?? "text/plain; charset=utf-8"
        let media = mediaType(contentType)
        let typeParameters = parameters(contentType)
        let dispositionHeader = headers["content-disposition"] ?? ""

        if media.hasPrefix("multipart/") {
            guard let boundary = typeParameters["boundary"] else { return [] }
            var results: [LeafPart] = []
            for part in splitParts(body, boundary: boundary) {
                results.append(contentsOf: collectLeafParts(part))
            }
            return results
        }

        if media == "message/rfc822" {
            return collectLeafParts(body)
        }

        return [LeafPart(
            headers: headers,
            body: body,
            media: media,
            typeParameters: typeParameters,
            disposition: mediaType(dispositionHeader),
            dispositionParameters: parameters(dispositionHeader)
        )]
    }

    /// Parses a complete RFC822 message once, preserving both the readable
    /// body and any file-bearing MIME parts. Attachments are decoded eagerly
    /// because the app currently fetches the complete message anyway.
    static func parsedContent(from data: Data) -> (text: String, attachments: [MailAttachment]) {
        let leaves = collectLeafParts(data)
        let textParts = leaves.compactMap { part -> Part? in
            guard part.media.isEmpty || part.media.hasPrefix("text/") else { return nil }
            let text = decodeBody(
                part.body,
                encoding: part.headers["content-transfer-encoding"] ?? "",
                charset: part.typeParameters["charset"]
            )
            return Part(type: part.media.isEmpty ? "text/plain" : part.media, text: text)
        }

        let text: String
        if let plain = textParts.first(where: {
            $0.type == "text/plain" && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) {
            text = clean(plain.text)
        } else if let html = textParts.first(where: { $0.type == "text/html" }) {
            text = htmlToText(html.text)
        } else {
            text = clean(textParts.first?.text ?? "")
        }

        let attachments = leaves.compactMap { part -> MailAttachment? in
            let rawName = part.dispositionParameters["filename"] ?? part.typeParameters["name"] ?? ""
            let filename = decodeHeader(rawName).trimmingCharacters(in: .whitespacesAndNewlines)
            let isFilePart = part.disposition == "attachment" || !filename.isEmpty
            guard isFilePart, !part.media.hasPrefix("text/") || !filename.isEmpty else { return nil }
            let decoded = decodeBinaryBody(part.body, encoding: part.headers["content-transfer-encoding"] ?? "")
            guard !decoded.isEmpty else { return nil }
            return MailAttachment(
                filename: filename.isEmpty ? "attachment" : filename,
                contentType: part.media.isEmpty ? "application/octet-stream" : part.media,
                data: decoded
            )
        }
        return (text, attachments)
    }

    static func split(_ data: Data) -> (headers: [String: String], body: Data) {
        if let range = data.firstRange(of: Data("\r\n\r\n".utf8)) {
            let headerData = data.subdata(in: data.startIndex..<range.lowerBound)
            let body = data.subdata(in: range.upperBound..<data.endIndex)
            return (headers(from: headerData), body)
        }
        if let range = data.firstRange(of: Data("\n\n".utf8)) {
            let headerData = data.subdata(in: data.startIndex..<range.lowerBound)
            let body = data.subdata(in: range.upperBound..<data.endIndex)
            return (headers(from: headerData), body)
        }
        return ([:], data)
    }

    static func mediaType(_ contentType: String) -> String {
        contentType
            .split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false)
            .first
            .map { String($0).trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
    }

    static func parameters(_ contentType: String) -> [String: String] {
        var result: [String: String] = [:]
        let pieces = contentType.split(separator: ";")
        for piece in pieces.dropFirst() {
            let trimmed = piece.trimmingCharacters(in: .whitespaces)
            guard let equals = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[trimmed.startIndex..<equals]).lowercased()
            var value = String(trimmed[trimmed.index(after: equals)...])
            if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
                value = String(value.dropFirst().dropLast())
            }
            result[key] = value
        }
        return result
    }

    static func splitParts(_ body: Data, boundary: String) -> [Data] {
        let bytes = [UInt8](body)
        let delimiter = Array("--\(boundary)".utf8)
        var parts: [Data] = []
        var partStart: Int?
        var index = 0

        func matches(at position: Int) -> Bool {
            guard position + delimiter.count <= bytes.count else { return false }
            for offset in 0..<delimiter.count where bytes[position + offset] != delimiter[offset] {
                return false
            }
            return true
        }

        while index < bytes.count {
            let atLineStart = index == 0 || bytes[index - 1] == 10
            if atLineStart && matches(at: index) {
                if let start = partStart {
                    var end = index
                    while end > start && (bytes[end - 1] == 10 || bytes[end - 1] == 13) { end -= 1 }
                    parts.append(Data(bytes[start..<end]))
                }
                index += delimiter.count
                if index + 1 < bytes.count, bytes[index] == 45, bytes[index + 1] == 45 {
                    partStart = nil
                    break
                }
                while index < bytes.count, bytes[index] != 10 { index += 1 }
                index += 1
                partStart = index
                continue
            }
            index += 1
        }

        if let start = partStart, start < bytes.count {
            var end = bytes.count
            while end > start && (bytes[end - 1] == 10 || bytes[end - 1] == 13) { end -= 1 }
            if end > start { parts.append(Data(bytes[start..<end])) }
        }
        return parts
    }

    static func decodeBinaryBody(_ body: Data, encoding: String) -> Data {
        let normalized = encoding.lowercased().trimmingCharacters(in: .whitespaces)
        if normalized.contains("base64") {
            let base64 = String(decoding: body, as: UTF8.self).filter { !$0.isWhitespace }
            return Data(base64Encoded: base64, options: .ignoreUnknownCharacters) ?? Data()
        }
        if normalized.contains("quoted-printable") {
            return decodeQuotedPrintable(body)
        }
        return body
    }

    static func decodeBody(_ body: Data, encoding: String, charset: String?) -> String {
        decodeString(decodeBinaryBody(body, encoding: encoding), charset: charset)
    }

    static func decodeQuotedPrintable(_ data: Data) -> Data {
        let bytes = [UInt8](data)
        var output = Data()
        var index = 0
        func hex(_ byte: UInt8) -> UInt8? {
            switch byte {
            case 48...57: return byte - 48
            case 65...70: return byte - 55
            case 97...102: return byte - 87
            default: return nil
            }
        }
        while index < bytes.count {
            let byte = bytes[index]
            if byte == 61 {
                if index + 1 < bytes.count, bytes[index + 1] == 13 {
                    index += 2
                    if index < bytes.count, bytes[index] == 10 { index += 1 }
                    continue
                }
                if index + 1 < bytes.count, bytes[index + 1] == 10 {
                    index += 2
                    continue
                }
                if index + 2 < bytes.count, let high = hex(bytes[index + 1]), let low = hex(bytes[index + 2]) {
                    output.append(high << 4 | low)
                    index += 3
                    continue
                }
            }
            output.append(byte)
            index += 1
        }
        return output
    }

    static func decodeQuotedPrintableText(_ text: String) -> Data? {
        let prepared = text.replacingOccurrences(of: "_", with: " ")
        return decodeQuotedPrintable(Data(prepared.utf8))
    }

    // MARK: HTML

    static func htmlToText(_ html: String) -> String {
        var text = html
        text = text.replacingOccurrences(
            of: "(?is)<(script|style|head)[^>]*>.*?</\\1>",
            with: " ",
            options: .regularExpression
        )
        text = preservingAnchorLinks(in: text)
        text = text.replacingOccurrences(of: "(?i)<br\\s*/?>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?i)<li[^>]*>", with: "\n• ", options: .regularExpression)
        text = text.replacingOccurrences(
            of: "(?i)</(p|div|tr|table|blockquote|h[1-6]|li)>",
            with: "\n\n",
            options: .regularExpression
        )
        text = text.replacingOccurrences(of: "(?i)<hr[^>]*>", with: "\n────────\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?s)<[^>]+>", with: "", options: .regularExpression)

        let named: [String: String] = [
            "&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"",
            "&apos;": "'", "&#39;": "'", "&mdash;": "—", "&ndash;": "–",
            "&hellip;": "…", "&rsquo;": "’", "&lsquo;": "‘", "&ldquo;": "“", "&rdquo;": "”"
        ]
        for (entity, replacement) in named {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }
        text = decodeNumericEntities(text)
        return clean(text)
    }

    /// HTML-only messages often use linked phrases rather than printing the
    /// URL. Keep the destination in the plain-text rendering so the reader can
    /// present it as a real clickable link.
    private static func preservingAnchorLinks(in html: String) -> String {
        let pattern = #"(?is)<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return html }
        let matches = regex.matches(in: html, range: NSRange(html.startIndex..<html.endIndex, in: html))
        guard !matches.isEmpty else { return html }

        var output = ""
        var cursor = html.startIndex
        for match in matches {
            guard let whole = Range(match.range, in: html),
                  let hrefRange = Range(match.range(at: 1), in: html),
                  let labelRange = Range(match.range(at: 2), in: html) else { continue }
            output += html[cursor..<whole.lowerBound]
            let href = html[hrefRange].trimmingCharacters(in: .whitespacesAndNewlines)
            let label = html[labelRange].trimmingCharacters(in: .whitespacesAndNewlines)
            if href.isEmpty || label.localizedCaseInsensitiveContains(href) {
                output += label
            } else {
                output += "\(label) (\(href))"
            }
            cursor = whole.upperBound
        }
        output += html[cursor...]
        return output
    }

    private static func decodeNumericEntities(_ text: String) -> String {
        guard text.contains("&#") else { return text }
        var result = ""
        var remainder = Substring(text)
        while let start = remainder.range(of: "&#") {
            result += remainder[remainder.startIndex..<start.lowerBound]
            let afterAmp = start.upperBound
            guard let semicolon = remainder[afterAmp...].firstIndex(of: ";") else {
                result += remainder[start.lowerBound...]
                return result
            }
            let body = remainder[afterAmp..<semicolon]
            let numberText = body.hasPrefix("x") || body.hasPrefix("X") ? String(body.dropFirst()) : String(body)
            let radix = body.hasPrefix("x") || body.hasPrefix("X") ? 16 : 10
            if let scalarValue = UInt32(numberText, radix: radix), let scalar = UnicodeScalar(scalarValue) {
                result.append(Character(scalar))
            } else {
                result += remainder[start.lowerBound...semicolon]
            }
            remainder = remainder[remainder.index(after: semicolon)...]
        }
        result += remainder
        return result
    }

    static func clean(_ text: String) -> String {
        var value = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "[ \t]+\n", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return value
    }
}

// MARK: - Header helpers

enum HeaderDate {
    private static let formats = [
        "EEE, d MMM yyyy HH:mm:ss Z",
        "d MMM yyyy HH:mm:ss Z",
        "EEE, d MMM yyyy HH:mm Z",
        "d MMM yyyy HH:mm Z",
        "EEE, d MMM yyyy HH:mm:ss zzz",
        "yyyy-MM-dd'T'HH:mm:ssZ"
    ]

    static func parse(_ raw: String?) -> Date? {
        guard var value = raw else { return nil }
        value = value.replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if let open = value.firstIndex(of: "("), let close = value.lastIndex(of: ")"), open < close {
            value = String(value[value.startIndex..<open]) + String(value[value.index(after: close)...])
        }
        value = value.trimmingCharacters(in: .whitespaces)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: value) { return date }
        }
        return nil
    }
}
