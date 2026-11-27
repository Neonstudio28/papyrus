import SwiftUI

struct ComposeSheet: View {
    let draft: Draft

    @EnvironmentObject private var model: MailModel
    @Environment(\.dismiss) private var dismiss

    @State private var accountID: UUID
    @State private var to: String
    @State private var cc: String
    @State private var subject: String
    @State private var bodyText: String
    @State private var sending = false
    @State private var errorText: String?

    init(draft: Draft) {
        self.draft = draft
        _accountID = State(initialValue: draft.accountID)
        _to = State(initialValue: draft.to)
        _cc = State(initialValue: draft.cc)
        _subject = State(initialValue: draft.subject)
        _bodyText = State(initialValue: draft.body)
    }

    private var account: MailAccount? {
        model.accounts.first { $0.id == accountID }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.hairline).frame(height: 1)
            fromRow
            fieldRow("To", text: $to, prompt: "name@example.com")
            fieldRow("Cc", text: $cc, prompt: "optional")
            fieldRow("Subject", text: $subject, prompt: "Subject")

            ZStack(alignment: .topLeading) {
                if bodyText.isEmpty {
                    Text("Write your message…")
                        .font(Theme.ui(13.5))
                        .foregroundStyle(Theme.tertiary)
                        .padding(.horizontal, 21)
                        .padding(.vertical, 15)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $bodyText)
                    .font(Theme.ui(13.5))
                    .lineSpacing(4)
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    .foregroundStyle(Theme.text.opacity(0.92))
                    .tint(Theme.warm)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            .frame(maxHeight: .infinity)

            if let errorText {
                HStack(spacing: 8) {
                    Rectangle().fill(Theme.warm).frame(width: 2, height: 12)
                    Text(errorText)
                        .font(Theme.ui(11.5))
                        .foregroundStyle(Theme.warm.opacity(0.95))
                        .lineLimit(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }

            Rectangle().fill(Theme.hairline).frame(height: 1)
            footer
        }
        .frame(width: 680, height: 540)
        .background(SettingsSurface())
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
        .padding(14)
        .presentationBackground(.clear)
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 10) {
            Text("New Message")
                .font(Theme.ui(14, .semibold))
                .foregroundStyle(Theme.text)
            Spacer()
            Button {
                dismiss()
            } label: {
                LucideIcon(name: "x", size: 12, stroke: 2.2, color: Theme.secondary)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Theme.ink(0.05))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Close (esc)")
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
    }

    private var fromRow: some View {
        HStack(spacing: 12) {
            fieldLabel("From")

            Menu {
                ForEach(model.accounts) { account in
                    Button {
                        accountID = account.id
                    } label: {
                        Text("\(account.displayName) — \(account.email)")
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(account?.email ?? "No account")
                        .font(Theme.ui(12.5))
                        .foregroundStyle(Theme.text.opacity(0.92))
                    LucideIcon(name: "chevron-down", size: 10, color: Theme.tertiary)
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Spacer()

            if let account {
                Text("SMTP \(account.smtpHost):\(account.smtpPort)")
                    .font(Theme.ui(10.5))
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 38)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private func fieldRow(_ label: String, text: Binding<String>, prompt: String) -> some View {
        HStack(spacing: 12) {
            fieldLabel(label)
            TextField(prompt, text: text)
                .textFieldStyle(.plain)
                .font(Theme.ui(12.5))
                .foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 16)
        .frame(height: 38)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(Theme.ui(11.5, .medium))
            .foregroundStyle(Theme.tertiary)
            .frame(width: 56, alignment: .leading)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text("⌘↩ to send")
                .font(Theme.ui(10.5))
                .foregroundStyle(Theme.tertiary)
            Spacer()
            Button {
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    LucideIcon(name: "trash", size: 11, color: Theme.secondary)
                    Text("Discard")
                        .font(Theme.ui(12))
                }
                    .foregroundStyle(Theme.secondary)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
            }
            .buttonStyle(.plain)

            Button {
                send()
            } label: {
                HStack(spacing: 7) {
                    if sending {
                        ProgressView().controlSize(.small).tint(Theme.onAccent)
                    } else {
                        LucideIcon(name: "send", size: 11, color: Theme.onAccent)
                    }
                    Text(sending ? "Sending…" : "Send")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(sending || to.trimmingCharacters(in: .whitespaces).isEmpty)
            .opacity(to.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    // MARK: Send

    private func send() {
        guard !sending else { return }
        sending = true
        errorText = nil
        var outgoing = draft
        outgoing.accountID = accountID
        outgoing.to = to
        outgoing.cc = cc
        outgoing.subject = subject
        outgoing.body = bodyText

        Task {
            do {
                try await model.send(outgoing)
                dismiss()
            } catch {
                errorText = error.localizedDescription
            }
            sending = false
        }
    }
}
