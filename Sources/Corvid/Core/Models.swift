import Foundation

// MARK: - Account

struct MailAccount: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var displayName: String = ""
    var email: String = ""
    var imapHost: String = ""
    var imapPort: Int = 993
    var smtpHost: String = ""
    var smtpPort: Int = 465
    var username: String = ""
    var accentHex: String = "9B8CFF"
    var signature: String = ""
    var isEnabled: Bool = true

    var initials: String {
        let source = displayName.isEmpty ? email : displayName
        let parts = source.split(separator: " ").prefix(2)
        if parts.count >= 2 {
            return parts.map { String($0.prefix(1)) }.joined().uppercased()
        }
        return String(source.prefix(2)).uppercased()
    }

    var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Folders

enum FolderRole: String, Codable, Hashable {
    case inbox, drafts, sent, archive, spam, trash, custom

    var symbol: String {
        switch self {
        case .inbox: return "inbox"
        case .drafts: return "square-pen"
        case .sent: return "send"
        case .archive: return "archive"
        case .spam: return "circle-x"
        case .trash: return "trash"
        case .custom: return "folder"
        }
    }

    var sortIndex: Int {
        switch self {
        case .inbox: return 0
        case .drafts: return 1
        case .sent: return 2
        case .archive: return 3
        case .spam: return 4
        case .trash: return 5
        case .custom: return 6
        }
    }
}

struct MailFolder: Identifiable, Hashable {
    let accountID: UUID
    let path: String
    let name: String
    let role: FolderRole
    var unread: Int = 0
    var total: Int = 0

    var id: String { "\(accountID.uuidString)|\(path)" }
}

// MARK: - List filter

enum MessageFilter: String, CaseIterable, Identifiable {
    case all, unread, flagged

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All"
        case .unread: return "Unread"
        case .flagged: return "Starred"
        }
    }

    var symbol: String {
        switch self {
        case .all: return "inbox"
        case .unread: return "circle"
        case .flagged: return "star"
        }
    }
}

// MARK: - Messages

struct MailAddress: Hashable {
    var name: String
    var email: String

    var display: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? email : trimmed
    }

    var initials: String {
        let source = display.isEmpty ? email : display
        let parts = source.split(whereSeparator: { $0 == " " || $0 == "." || $0 == "@" }).prefix(2)
        if parts.isEmpty { return "?" }
        return parts.map { String($0.prefix(1)) }.joined().uppercased()
    }
}

struct MailMessage: Identifiable, Hashable {
    let accountID: UUID
    let folderPath: String
    let uid: Int
    var from: MailAddress
    var to: [MailAddress]
    var cc: [MailAddress] = []
    var subject: String
    var date: Date
    var snippet: String
    var isUnread: Bool
    var isFlagged: Bool
    var size: Int

    var id: String { "\(accountID.uuidString)|\(folderPath)|\(uid)" }
}

// MARK: - Selection

enum FolderSelection: Hashable {
    case unified
    case folder(accountID: UUID, path: String, name: String)

    var isUnified: Bool {
        if case .unified = self { return true }
        return false
    }

    var accountID: UUID? {
        if case .folder(let id, _, _) = self { return id }
        return nil
    }

    var path: String {
        if case .folder(_, let path, _) = self { return path }
        return "INBOX"
    }

    var title: String {
        if case .folder(_, _, let name) = self { return name }
        return "All Inboxes"
    }
}

// MARK: - Compose

struct DraftAttachment: Identifiable, Hashable {
    var id = UUID()
    var filename: String
    var contentType: String
    var data: Data

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
    }
}

struct MailAttachment: Identifiable, Hashable {
    var id = UUID()
    var filename: String
    var contentType: String
    var data: Data

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
    }
}

struct Draft: Identifiable, Hashable {
    var id = UUID()
    var accountID: UUID
    var to: String = ""
    var cc: String = ""
    var bcc: String = ""
    var subject: String = ""
    var body: String = ""
    var attachments: [DraftAttachment] = []

    private static func splitAddresses(_ raw: String) -> [String] {
        raw.split(whereSeparator: { $0 == "," || $0 == ";" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var recipients: [String] { Self.splitAddresses(to) }
    var allRecipients: [String] { Self.splitAddresses(to) + Self.splitAddresses(cc) + Self.splitAddresses(bcc) }
}

// MARK: - Address parsing

enum AddressParser {
    static func parseList(_ raw: String) -> [MailAddress] {
        var results: [MailAddress] = []
        var current = ""
        var depth = 0
        var inQuotes = false
        for character in raw {
            switch character {
            case "\"":
                inQuotes.toggle()
                current.append(character)
            case "<":
                depth += 1
                current.append(character)
            case ">":
                depth = max(0, depth - 1)
                current.append(character)
            case "," where depth == 0 && !inQuotes:
                if let address = parseSingle(current) { results.append(address) }
                current = ""
            default:
                current.append(character)
            }
        }
        if let address = parseSingle(current) { results.append(address) }
        return results
    }

    static func parseSingle(_ raw: String) -> MailAddress? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return nil }
        value = value.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")

        if let open = value.firstIndex(of: "<"), let close = value.lastIndex(of: ">"), open < close {
            let email = String(value[value.index(after: open)..<close]).trimmingCharacters(in: .whitespaces)
            var name = String(value[value.startIndex..<open]).trimmingCharacters(in: .whitespaces)
            name = name.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            guard email.contains("@") else { return nil }
            return MailAddress(name: MIME.decodeHeader(name), email: email)
        }

        let cleaned = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
        guard cleaned.contains("@") else { return nil }
        return MailAddress(name: "", email: cleaned)
    }
}
