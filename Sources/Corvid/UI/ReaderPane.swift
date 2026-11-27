import SwiftUI
import AppKit

struct ReaderPane: View {
    @EnvironmentObject private var model: MailModel
    @EnvironmentObject private var preferences: Preferences

    var body: some View {
        Group {
            if let message = model.selectedMessage {
                reader(for: message)
            } else if model.accounts.isEmpty {
                EmptyView()
            } else {
                hint
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [Theme.reader.opacity(0.95), Theme.reader.opacity(0.74)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    // MARK: Reader

    private func reader(for message: MailMessage) -> some View {
        let account = model.account(message.accountID)
        let accent = model.accent(for: account ?? MailAccount())
        let subjectSize = CGFloat(min(26, max(21, preferences.readerTextSize + 8)))

        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 9) {
                    Text("\(MailService.display(path: message.folderPath))  ·  \(account?.email ?? "")")
                        .font(Theme.ui(11))
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                    Text(message.subject)
                        .font(Fonts.redaction(subjectSize))
                        .foregroundStyle(Theme.text)
                        .lineSpacing(2)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 18)

                HStack(alignment: .center, spacing: 11) {
                    AccountAvatar(initials: message.from.initials, color: accent, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(message.from.display)
                            .font(Theme.ui(13, .medium))
                            .foregroundStyle(Theme.text.opacity(0.94))
                        Text(message.from.email)
                            .font(Theme.ui(11.5))
                            .foregroundStyle(Theme.tertiary)
                    }
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(TimeLabel.long(message.date))
                            .font(Theme.ui(11.5))
                            .foregroundStyle(Theme.secondary)
                        Text(recipientLine(message))
                            .font(Theme.ui(11))
                            .foregroundStyle(Theme.tertiary)
                            .lineLimit(1)
                    }
                }
                .padding(.bottom, 14)

                actions(for: message)
                    .padding(.bottom, 18)

                if let summary = model.summaries[message.id] {
                    summaryCard(summary)
                        .padding(.bottom, 18)
                } else if model.summarizingID == message.id {
                    summaryLoading
                        .padding(.bottom, 18)
                }

                Rectangle().fill(Theme.hairline).frame(height: 1)
                body(for: message).padding(.top, 20)
            }
            .padding(.horizontal, 32)
            .padding(.top, 26)
            .padding(.bottom, 48)
            .frame(maxWidth: 700, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.automatic)
    }

    private func actions(for message: MailMessage) -> some View {
        HStack(spacing: 7) {
            CapsuleAction(title: "Reply", symbol: "reply") {
                model.reply(to: message)
            }
            CapsuleAction(title: "Reply All", symbol: "reply") {
                model.replyAll(to: message)
            }
            CapsuleAction(title: "Forward", symbol: "send") {
                model.forward(message)
            }
            CapsuleAction(
                title: model.summarizingID == message.id ? "Summarising…" : "Summarise",
                symbol: "sparkles",
                isActive: model.summarizingID == message.id
            ) {
                model.summarize(message)
            }

            Spacer(minLength: 8)

            ReaderIconButton(
                symbol: "star",
                tint: message.isFlagged ? Theme.warm : Theme.ink(0.55),
                help: message.isFlagged ? "Remove star" : "Star message"
            ) {
                model.toggleStar(message)
            }

            if model.canArchive(message) {
                ReaderIconButton(symbol: "archive", help: "Archive") {
                    model.archive(message)
                }
            }

            if model.spamFolder(for: message.accountID) != nil {
                ReaderIconButton(symbol: "circle-x", help: "Move to Spam") {
                    model.moveToSpam(message)
                }
            }

            Menu {
                ForEach(model.movableFolders(for: message)) { folder in
                    Button(folder.name) { model.move(message, to: folder) }
                }
            } label: {
                LucideIcon(name: "folder", size: 13, stroke: 1.7, color: Theme.ink(0.55))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .help("Move to folder")

            ReaderIconButton(symbol: "mail-open", help: "Mark as unread") {
                model.markUnread(message)
            }

            ReaderIconButton(symbol: "copy", help: "Copy message text") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.bodies[message.id] ?? "", forType: .string)
                model.status = "Message text copied to the clipboard."
            }

            ReaderIconButton(
                symbol: "trash",
                tint: Theme.danger.opacity(0.85),
                help: model.isInTrash(message) ? "Delete permanently" : "Move to Trash"
            ) {
                model.requestDelete(message)
            }
        }
    }

    private func recipientLine(_ message: MailMessage) -> String {
        guard !message.to.isEmpty else { return "No recipients" }
        let names = message.to.prefix(3).map(\.display).joined(separator: ", ")
        let ccCount = message.cc.count
        return ccCount > 0 ? "to \(names) · cc \(ccCount)" : "to \(names)"
    }

    // MARK: Body

    @ViewBuilder
    private func body(for message: MailMessage) -> some View {
        if let text = model.bodies[message.id] {
            VStack(alignment: .leading, spacing: 20) {
                Text(linkedText(text))
                    .font(Theme.ui(CGFloat(preferences.readerTextSize)))
                    .foregroundStyle(Theme.text.opacity(0.9))
                    .lineSpacing(CGFloat(max(4, (preferences.readerTextSize - 13.5) * 1.2 + 5)))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let attachments = model.attachments[message.id], !attachments.isEmpty {
                    attachmentSection(attachments)
                }
            }
        } else {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Loading message…")
                    .font(Theme.ui(11.5))
                    .foregroundStyle(Theme.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 30)
        }
    }

    private func attachmentSection(_ attachments: [MailAttachment]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                LucideIcon(name: "paperclip", size: 12, color: Theme.secondary)
                Text("\(attachments.count) attachment\(attachments.count == 1 ? "" : "s")")
                    .font(Theme.ui(11.5, .semibold))
                    .foregroundStyle(Theme.secondary)
            }

            ForEach(attachments) { attachment in
                HStack(spacing: 10) {
                    LucideIcon(name: "paperclip", size: 13, color: Theme.cool)
                        .frame(width: 30, height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Theme.cool.opacity(0.08))
                        )
                    VStack(alignment: .leading, spacing: 1) {
                        Text(attachment.filename)
                            .font(Theme.ui(12, .medium))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text("\(attachment.contentType) · \(attachment.sizeText)")
                            .font(Theme.ui(10.5))
                            .foregroundStyle(Theme.tertiary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Save") { save(attachment) }
                        .buttonStyle(.plain)
                        .font(Theme.ui(11.5, .medium))
                        .foregroundStyle(Theme.cool)
                        .padding(.horizontal, 10)
                        .frame(height: 25)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Theme.cool.opacity(0.08))
                        )
                }
                .padding(9)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.ink(0.025))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 0.8)
                )
            }
        }
    }

    private func save(_ attachment: MailAttachment) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = attachment.filename
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try attachment.data.write(to: url, options: .atomic)
            model.status = "Saved \(attachment.filename)"
        } catch {
            model.status = "Could not save attachment: \(error.localizedDescription)"
        }
    }

    /// Plain-text mail still contains live web addresses. Build the attributed
    /// string ourselves because SwiftUI does not make bare URLs clickable.
    private func linkedText(_ text: String) -> AttributedString {
        var output = AttributedString()
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let nsText = text as NSString
        let matches = detector?.matches(in: text, range: NSRange(location: 0, length: nsText.length)) ?? []
        var location = 0

        for match in matches {
            guard let range = Range(match.range, in: text) else { continue }
            let plainRange = NSRange(location: location, length: match.range.location - location)
            if plainRange.length > 0, let plain = Range(plainRange, in: text) {
                output.append(AttributedString(String(text[plain])))
            }

            var link = AttributedString(String(text[range]))
            if let url = match.url {
                link.link = url
                link.foregroundColor = Theme.cool
                link.underlineStyle = .single
                output.append(link)
            } else {
                output.append(AttributedString(String(text[range])))
            }
            location = match.range.location + match.range.length
        }

        if location < nsText.length,
           let tail = Range(NSRange(location: location, length: nsText.length - location), in: text) {
            output.append(AttributedString(String(text[tail])))
        }
        return output
    }

    // MARK: Summary

    private func summaryCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                LucideIcon(name: "sparkles", size: 12, color: Theme.warm)
                Text("Summary")
                    .font(Theme.ui(11.5, .semibold))
                    .foregroundStyle(Theme.warm)
                Text("· \(preferences.aiModel)")
                    .font(Theme.ui(11))
                    .foregroundStyle(Theme.tertiary)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    model.status = "Summary copied."
                } label: {
                    LucideIcon(name: "copy", size: 11, color: Theme.tertiary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Copy summary")
            }
            Text(text)
                .font(Theme.ui(12.5))
                .foregroundStyle(Theme.text.opacity(0.88))
                .lineSpacing(4)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.warm.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.warm.opacity(0.16), lineWidth: 0.8)
        )
    }

    private var summaryLoading: some View {
        HStack(spacing: 9) {
            ProgressView().controlSize(.small)
            Text("Summarising…")
                .font(Theme.ui(11.5))
                .foregroundStyle(Theme.warm.opacity(0.9))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.warm.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.warm.opacity(0.14), lineWidth: 0.8)
        )
    }

    // MARK: Empty

    private var hint: some View {
        VStack(spacing: 10) {
            LucideIcon(name: "mail-open", size: 24, stroke: 1.4, color: Theme.tertiary)
            Text("Select a message")
                .font(Theme.ui(13, .medium))
                .foregroundStyle(Theme.secondary)
            Text("⇧⌘S to summarise")
                .font(Theme.ui(11))
                .foregroundStyle(Theme.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ReaderIconButton: View {
    var symbol: String
    var tint: Color = Theme.ink(0.55)
    var help: String
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            LucideIcon(name: symbol, size: 13, color: hovering ? Theme.ink(0.95) : tint)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Theme.ink(hovering ? 0.08 : 0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 0.8)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(help)
    }
}
