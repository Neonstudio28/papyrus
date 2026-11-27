import Foundation

/// Opt-in sample mailbox used for design previews and screenshots.
/// Activated only when the app is launched with PAPURUS_DEMO=1 in the
/// environment; the normal app path never touches this data.
enum DemoMail {
    static let isEnabled = ProcessInfo.processInfo.environment["PAPURUS_DEMO"] == "1"

    private static let studioID = UUID(uuidString: "D1E0C0DE-0000-4000-8000-000000000001")!
    private static let personalID = UUID(uuidString: "D1E0C0DE-0000-4000-8000-000000000002")!

    static var accounts: [MailAccount] {
        [
            MailAccount(
                id: studioID,
                displayName: "Example Studio",
                email: "studio@example.com",
                imapHost: "imap.fastmail.com",
                smtpHost: "smtp.fastmail.com",
                username: "studio@example.com",
                accentHex: "D9A066"
            ),
            MailAccount(
                id: personalID,
                displayName: "Ada Example",
                email: "ada@example.com",
                imapHost: "imap.fastmail.com",
                smtpHost: "smtp.fastmail.com",
                username: "ada@example.com",
                accentHex: "8AA6BD"
            )
        ]
    }

    static var folders: [UUID: [MailFolder]] {
        [
            studioID: [
                MailFolder(accountID: studioID, path: "INBOX", name: "Inbox", role: .inbox, unread: 4, total: 10),
                MailFolder(accountID: studioID, path: "Archive", name: "Archive", role: .archive),
                MailFolder(accountID: studioID, path: "Drafts", name: "Drafts", role: .drafts),
                MailFolder(accountID: studioID, path: "Sent", name: "Sent", role: .sent),
                MailFolder(accountID: studioID, path: "Trash", name: "Trash", role: .trash)
            ],
            personalID: [
                MailFolder(accountID: personalID, path: "INBOX", name: "Inbox", role: .inbox, unread: 2, total: 3),
                MailFolder(accountID: personalID, path: "Archive", name: "Archive", role: .archive),
                MailFolder(accountID: personalID, path: "Drafts", name: "Drafts", role: .drafts),
                MailFolder(accountID: personalID, path: "Sent", name: "Sent", role: .sent),
                MailFolder(accountID: personalID, path: "Trash", name: "Trash", role: .trash)
            ]
        ]
    }

    static func messages(for path: String) -> [MailMessage] {
        guard path == "INBOX" else { return [] }
        return allMessages.sorted { $0.date > $1.date }
    }

    private static func minutesAgo(_ minutes: Double) -> Date {
        Date().addingTimeInterval(-minutes * 60)
    }

    private static var allMessages: [MailMessage] {
        [
            MailMessage(
                accountID: studioID, folderPath: "INBOX", uid: 1042,
                from: MailAddress(name: "Ari Sender", email: "ari@example.com"),
                to: [MailAddress(name: "", email: "studio@example.com")],
                subject: "Q3 rollout — final schedule",
                date: minutesAgo(23),
                snippet: "The rollout is confirmed for Tuesday. Please review the migration notes before Monday's standup and flag anything blocking before Friday.",
                isUnread: true, isFlagged: true, size: 18_400
            ),
            MailMessage(
                accountID: studioID, folderPath: "INBOX", uid: 1041,
                from: MailAddress(name: "Morgan Sender", email: "morgan@example.com"),
                to: [MailAddress(name: "", email: "studio@example.com")],
                subject: "Re: Licensing for the print run",
                date: minutesAgo(96),
                snippet: "Legal signed off on the extended licence. Sending the countersigned PDF today — one small change to clause 4 we should discuss.",
                isUnread: true, isFlagged: false, size: 12_100
            ),
            MailMessage(
                accountID: studioID, folderPath: "INBOX", uid: 1040,
                from: MailAddress(name: "Jules Sender", email: "jules@example.com"),
                to: [MailAddress(name: "", email: "studio@example.com")],
                subject: "Contract redlines attached",
                date: minutesAgo(212),
                snippet: "Attached are the redlines from our counsel. The only substantive change is the termination window — everything else is typographic.",
                isUnread: true, isFlagged: false, size: 442_000
            ),
            MailMessage(
                accountID: personalID, folderPath: "INBOX", uid: 517,
                from: MailAddress(name: "Elena Example", email: "elena@example.com"),
                to: [MailAddress(name: "", email: "ada@example.com")],
                subject: "Sunday dinner?",
                date: minutesAgo(280),
                snippet: "We are doing dinner on Sunday at five. Bring dessert if you are coming — and tell Sam he is on salad duty.",
                isUnread: true, isFlagged: false, size: 8_300
            ),
            MailMessage(
                accountID: personalID, folderPath: "INBOX", uid: 516,
                from: MailAddress(name: "Sam Example", email: "sam@example.com"),
                to: [MailAddress(name: "", email: "ada@example.com")],
                subject: "Portfolio feedback",
                date: minutesAgo(540),
                snippet: "Finally pushed the new case studies. Would love your eyes on the editorial section before I send it to the gallery.",
                isUnread: true, isFlagged: false, size: 9_800
            ),
            MailMessage(
                accountID: studioID, folderPath: "INBOX", uid: 1039,
                from: MailAddress(name: "Priya Example", email: "priya@example.com"),
                to: [MailAddress(name: "", email: "studio@example.com")],
                subject: "Coffee during the conference?",
                date: minutesAgo(1_180),
                snippet: "Heard you are speaking at the design week. I would love to grab coffee and show you the studio while you are in town.",
                isUnread: false, isFlagged: false, size: 7_600
            ),
            MailMessage(
                accountID: studioID, folderPath: "INBOX", uid: 1038,
                from: MailAddress(name: "ExamplePay", email: "receipts@example.com"),
                to: [MailAddress(name: "", email: "studio@example.com")],
                subject: "Your payout is on the way",
                date: minutesAgo(1_620),
                snippet: "Your payout was sent to your bank account. It should arrive within two business days.",
                isUnread: false, isFlagged: false, size: 6_200
            ),
            MailMessage(
                accountID: personalID, folderPath: "INBOX", uid: 515,
                from: MailAddress(name: "Example Bank", email: "statements@example.com"),
                to: [MailAddress(name: "", email: "ada@example.com")],
                subject: "Your November statement is ready",
                date: minutesAgo(2_100),
                snippet: "Your statement for November is now available in online banking. This is an automated message — please do not reply.",
                isUnread: false, isFlagged: false, size: 5_100
            ),
            MailMessage(
                accountID: studioID, folderPath: "INBOX", uid: 1037,
                from: MailAddress(name: "ExampleHub", email: "notifications@example.com"),
                to: [MailAddress(name: "", email: "studio@example.com")],
                subject: "[demo-project] Pull request: Extract the IMAP body parser",
                date: minutesAgo(2_880),
                snippet: "A contributor opened a pull request: the MIME walker is now its own type, which simplifies the fetch path.",
                isUnread: false, isFlagged: false, size: 21_300
            ),
            MailMessage(
                accountID: studioID, folderPath: "INBOX", uid: 1036,
                from: MailAddress(name: "Interface Weekly", email: "newsletter@example.com"),
                to: [MailAddress(name: "", email: "studio@example.com")],
                subject: "Issue #214 — The quiet interface",
                date: minutesAgo(4_460),
                snippet: "This week: typography as infrastructure, the return of the desktop metaphor, and why your settings page is lying to you.",
                isUnread: false, isFlagged: false, size: 33_800
            ),
            MailMessage(
                accountID: studioID, folderPath: "INBOX", uid: 1035,
                from: MailAddress(name: "Taylor Sender", email: "taylor@example.com"),
                to: [MailAddress(name: "", email: "studio@example.com")],
                subject: "Invoice paid",
                date: minutesAgo(5_900),
                snippet: "Payment received in full — thank you. The remainder of the series ships at the end of the month as agreed.",
                isUnread: false, isFlagged: false, size: 4_900
            )
        ]
    }

    static var bodies: [String: String] {
        var result: [String: String] = [:]
        let paragraphs: [String: String] = [
            "1042": """
            Hi,

            The rollout is confirmed for Tuesday. Please review the migration notes before Monday's standup and flag anything blocking before Friday.

            The checklist lives in the shared drive; I will walk through the two open items on the call. If the staging window holds, we can ship the remaining regions the same afternoon.

            Best,
            Ari
            """,
            "1041": """
            Hello,

            Legal signed off on the extended licence this morning. I am sending the countersigned PDF today — there is one small change to clause 4 (the second print run) that we should discuss on the call.

            Everything else matches the draft we agreed on.

            Warmly,
            Morgan
            """,
            "1040": """
            Hi,

            Attached are the redlines from our counsel. The only substantive change is the termination window — everything else is typographic.

            If the language works for you, we can sign this week and start the engagement on the first.

            Regards,
            Jules
            """,
            "517": """
            Dear Ada,

            We are doing dinner on Sunday at five. Bring dessert if you are coming — and tell Sam he is on salad duty.

            Kram,
            Elena
            """,
            "516": """
            Hey Ada,

            Finally pushed the new case studies. Would love your eyes on the editorial section before I send it to the gallery — especially the pacing on the second one.

            No rush. Thanks either way.

            Sam
            """,
            "1039": """
            Hi,

            Heard you are speaking at the design week. I would love to grab coffee and show you the studio while you are here — we are ten minutes from the main venue.

            Any morning except Thursday works.

            Priya
            """,
            "1038": "Your payout was sent to your bank account. It should arrive within two business days. You can track past payouts from the Balance section of the dashboard.",
            "515": "Your statement for November is now available in online banking. This is an automated message — please do not reply.",
            "1037": "A contributor opened a pull request: the MIME walker is now its own type, which simplifies the fetch path. Checks are green; review when you get a chance.",
            "1036": "This week: typography as infrastructure, the return of the desktop metaphor, and why your settings page is lying to you. Plus three portfolios we keep reopening.",
            "1035": "Payment received in full — thank you. The remainder of the series ships at the end of the month as agreed."
        ]
        for message in allMessages {
            if let text = paragraphs[String(message.uid)] {
                result[message.id] = text
            }
        }
        return result
    }
}
