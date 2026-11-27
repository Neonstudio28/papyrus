import SwiftUI

struct ProviderPreset: Identifiable, Hashable {
    var id: String
    var name: String
    var imapHost: String
    var smtpHost: String
    var note: String

    static let all: [ProviderPreset] = [
        ProviderPreset(
            id: "custom",
            name: "Custom",
            imapHost: "",
            smtpHost: "",
            note: "Enter the IMAP and SMTP hosts your mail provider publishes. Most use port 993 for IMAP and 465 for SMTP."
        ),
        ProviderPreset(
            id: "gmail",
            name: "Gmail",
            imapHost: "imap.gmail.com",
            smtpHost: "smtp.gmail.com",
            note: "Google requires a 16-character app password when 2-step verification is on."
        ),
        ProviderPreset(
            id: "icloud",
            name: "iCloud",
            imapHost: "imap.mail.me.com",
            smtpHost: "smtp.mail.me.com",
            note: "Generate an app-specific password at account.apple.com."
        ),
        ProviderPreset(
            id: "fastmail",
            name: "Fastmail",
            imapHost: "imap.fastmail.com",
            smtpHost: "smtp.fastmail.com",
            note: "Create an app password scoped to IMAP and SMTP."
        ),
        ProviderPreset(
            id: "outlook",
            name: "Outlook",
            imapHost: "outlook.office365.com",
            smtpHost: "smtp-mail.outlook.com",
            note: "Microsoft may require OAuth or an app password for IMAP."
        ),
        ProviderPreset(
            id: "yahoo",
            name: "Yahoo",
            imapHost: "imap.mail.yahoo.com",
            smtpHost: "smtp.mail.yahoo.com",
            note: "Yahoo requires an app password."
        ),
        ProviderPreset(
            id: "zoho",
            name: "Zoho",
            imapHost: "imap.zoho.com",
            smtpHost: "smtp.zoho.com",
            note: "Use your full address as the username."
        )
    ]

    static func match(_ account: MailAccount) -> ProviderPreset {
        guard !account.imapHost.isEmpty else { return all[0] }
        return all.first { $0.imapHost.caseInsensitiveCompare(account.imapHost) == .orderedSame } ?? all[0]
    }
}

struct AccountEditor: View {
    @EnvironmentObject private var model: MailModel
    @Environment(\.dismiss) private var dismiss

    @State private var account: MailAccount
    @State private var password: String = ""
    @State private var presetID: String
    @State private var testing = false
    @State private var testMessage: String?
    @State private var testFailed = false
    @FocusState private var focused: Field?

    private enum Field: Hashable {
        case displayName, email, username, password, imapHost, smtpHost, signature
    }

    init(account: MailAccount) {
        _account = State(initialValue: account)
        _presetID = State(initialValue: ProviderPreset.match(account).id)
    }

    private var isExisting: Bool {
        model.accounts.contains { $0.id == account.id }
    }

    private var preset: ProviderPreset {
        ProviderPreset.all.first { $0.id == presetID } ?? ProviderPreset.all[0]
    }

    // MARK: Validation

    private var trimmedEmail: String {
        account.email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var emailValid: Bool {
        let value = trimmedEmail
        guard value.contains("@"), !value.contains(where: { $0.isWhitespace || $0 == "<" || $0 == ">" || $0 == "," || $0 == ";" }) else {
            return false
        }
        return value.split(separator: "@").count == 2
    }

    private func hostValid(_ host: String) -> Bool {
        let value = host.trimmingCharacters(in: .whitespacesAndNewlines)
        return !value.isEmpty && !value.contains(where: { $0.isWhitespace || $0 == "/" || $0 == "<" || $0 == ">" })
    }

    private var portsValid: Bool {
        (1...65535).contains(account.imapPort) && (1...65535).contains(account.smtpPort)
    }

    private var canConnect: Bool {
        emailValid && hostValid(account.imapHost) && hostValid(account.smtpHost) && portsValid
    }

    private var canSave: Bool {
        canConnect && (isExisting || !password.isEmpty)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.ink(0.08)).frame(height: 1)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 12) {
                    providerCard
                    identityCard
                    serversCard
                    signatureCard
                    testResult
                }
                .padding(18)
            }
            .scrollIndicators(.never)

            Rectangle().fill(Theme.ink(0.08)).frame(height: 1)
            footer
        }
        .frame(width: 640, height: 700)
        .background(SettingsSurface())
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
        .presentationBackground(.clear)
        .onAppear {
            if !isExisting, focused == nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    focused = .displayName
                }
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.ink(0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Theme.ink(0.1), lineWidth: 0.8)
                    )
                BrandMark(size: 24, color: Theme.ink(0.9))
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 1) {
                Text(isExisting ? "Edit mailbox" : "Add mailbox")
                    .font(Fonts.funnel(17, weight: 600))
                    .foregroundStyle(Theme.text)
                Text("IMAP + SMTP · credentials stay in your Keychain")
                    .font(Theme.ui(10.5))
                    .foregroundStyle(Theme.tertiary)
            }

            Spacer(minLength: 8)

            Button {
                dismiss()
            } label: {
                LucideIcon(name: "x", size: 11, stroke: 2.2, color: Theme.ink(0.65))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Theme.ink(0.07)))
                    .overlay(Circle().strokeBorder(Theme.ink(0.08), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 18)
        .frame(height: 66)
    }

    // MARK: Cards

    private var providerCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("Provider")

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 96), spacing: 6, alignment: .leading)],
                alignment: .leading,
                spacing: 6
            ) {
                ForEach(ProviderPreset.all) { item in
                    ChoiceChip(title: item.name, isSelected: presetID == item.id) {
                        apply(item)
                    }
                }
            }

            Text(preset.note)
                .font(Theme.ui(10.5))
                .foregroundStyle(Theme.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .settingsCard()
    }

    private var identityCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Identity")

            HStack(alignment: .top, spacing: 10) {
                field("Display name", prompt: "Your name", text: $account.displayName, focus: .displayName)
                field("Address", prompt: "you@example.com", text: $account.email, focus: .email)
            }

            if !trimmedEmail.isEmpty && !emailValid {
                hint("Enter a valid email address.", tone: Theme.warm)
            }

            HStack(alignment: .top, spacing: 10) {
                field("Username", prompt: "Defaults to the address", text: $account.username, focus: .username)
                secureField(
                    "Password",
                    prompt: isExisting ? "Unchanged" : "App password",
                    text: $password,
                    focus: .password
                )
            }

            if isExisting {
                Text("Leave the password blank to keep the one already saved in Keychain.")
                    .font(Theme.ui(11))
                    .foregroundStyle(Theme.tertiary)
            } else if password.isEmpty {
                hint("An app password is required for a new account.", tone: Theme.tertiary)
            }
        }
        .padding(14)
        .settingsCard()
    }

    private var serversCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Servers")

            HStack(alignment: .top, spacing: 10) {
                field("IMAP host", prompt: "imap.yourdomain.com", text: $account.imapHost, focus: .imapHost)
                portField("IMAP port", value: $account.imapPort)
            }

            HStack(alignment: .top, spacing: 10) {
                field("SMTP host", prompt: "smtp.yourdomain.com", text: $account.smtpHost, focus: .smtpHost)
                portField("SMTP port", value: $account.smtpPort)
            }

            Text("Both connections use TLS. IMAP defaults to 993 and sending uses implicit TLS on 465.")
                .font(Theme.ui(11))
                .foregroundStyle(Theme.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .settingsCard()
    }

    private var signatureCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Signature")

            ZStack(alignment: .topLeading) {
                if account.signature.isEmpty {
                    Text("Optional sign-off appended to new messages")
                        .font(Theme.ui(11.5))
                        .foregroundStyle(Theme.ink(0.24))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 9)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $account.signature)
                    .font(Theme.ui(12))
                    .foregroundStyle(Theme.text)
                    .scrollContentBackground(.hidden)
                    .focused($focused, equals: .signature)
                    .padding(4)
            }
            .frame(height: 68)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.ink(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        focused == .signature ? Theme.warm.opacity(0.5) : Theme.ink(0.08),
                        lineWidth: 0.9
                    )
            )
        }
        .padding(14)
        .settingsCard()
    }

    @ViewBuilder
    private var testResult: some View {
        if let testMessage {
            HStack(alignment: .top, spacing: 9) {
                LucideIcon(
                    name: testFailed ? "circle-x" : "circle-check",
                    size: 11,
                    color: testFailed ? Theme.warm : Theme.mint
                )
                Text(testMessage)
                    .font(Theme.ui(11))
                    .foregroundStyle(testFailed ? Theme.warm.opacity(0.9) : Theme.mint.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill((testFailed ? Theme.warm : Theme.mint).opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder((testFailed ? Theme.warm : Theme.mint).opacity(0.2), lineWidth: 0.8)
            )
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 10) {
            Button {
                test()
            } label: {
                HStack(spacing: 6) {
                    if testing {
                        ProgressView().controlSize(.small)
                    } else {
                        LucideIcon(name: "zap", size: 10, color: Theme.text)
                    }
                    Text("Test connection")
                }
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(testing || !canConnect)
            .opacity(canConnect ? 1 : 0.45)

            Spacer(minLength: 8)

            Button("Cancel") {
                dismiss()
            }
            .buttonStyle(.plain)
            .font(Theme.ui(11.5))
            .foregroundStyle(Theme.tertiary)
            .padding(.horizontal, 8)

            Button {
                save()
            } label: {
                HStack(spacing: 7) {
                    LucideIcon(name: isExisting ? "check" : "plus", size: 11, color: Theme.onAccent)
                    Text(isExisting ? "Save changes" : "Add mailbox")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!canSave)
            .opacity(canSave ? 1 : 0.4)
        }
        .padding(.horizontal, 18)
        .frame(height: 60)
    }

    // MARK: Fields

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(Theme.ui(11.5, .semibold))
            .foregroundStyle(Theme.tertiary)
    }

    private func hint(_ text: String, tone: Color) -> some View {
        Text(text)
            .font(Theme.ui(11))
            .foregroundStyle(tone)
    }

    private func field(
        _ label: String,
        prompt: String,
        text: Binding<String>,
        focus: Field
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldLabel(label)
            TextField(prompt, text: text)
                .textFieldStyle(.plain)
                .font(Theme.ui(12.5))
                .foregroundStyle(Theme.text)
                .focused($focused, equals: focus)
                .padding(.horizontal, 10)
                .frame(height: 31)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.ink(0.055))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            focused == focus ? Theme.warm.opacity(0.55) : Theme.ink(0.08),
                            lineWidth: 0.9
                        )
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func secureField(
        _ label: String,
        prompt: String,
        text: Binding<String>,
        focus: Field
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldLabel(label)
            SecureField(prompt, text: text)
                .textFieldStyle(.plain)
                .font(Theme.ui(12.5))
                .foregroundStyle(Theme.text)
                .focused($focused, equals: focus)
                .padding(.horizontal, 10)
                .frame(height: 31)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.ink(0.055))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            focused == focus ? Theme.warm.opacity(0.55) : Theme.ink(0.08),
                            lineWidth: 0.9
                        )
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func portField(_ label: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldLabel(label)
            TextField("", value: value, format: .number)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .font(Theme.ui(12.5))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 8)
                .frame(width: 86, height: 31)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.ink(0.055))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            portsValid ? Theme.ink(0.08) : Theme.warm.opacity(0.5),
                            lineWidth: 0.9
                        )
                )
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(Theme.ui(11, .medium))
            .foregroundStyle(Theme.ink(0.42))
    }

    // MARK: Actions

    private func apply(_ item: ProviderPreset) {
        presetID = item.id
        guard item.id != "custom" else { return }
        account.imapHost = item.imapHost
        account.smtpHost = item.smtpHost
        account.imapPort = 993
        account.smtpPort = 465
        if account.username.isEmpty {
            account.username = account.email
        }
    }

    private func test() {
        var candidate = account
        candidate.email = candidate.email.trimmingCharacters(in: .whitespacesAndNewlines)
        candidate.imapHost = candidate.imapHost.trimmingCharacters(in: .whitespacesAndNewlines)
        candidate.smtpHost = candidate.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines)
        candidate.username = candidate.username.trimmingCharacters(in: .whitespacesAndNewlines)
        if candidate.username.isEmpty { candidate.username = candidate.email }

        guard canConnect else {
            testMessage = "Fill in a valid address, both hosts and valid ports first."
            testFailed = true
            return
        }

        testing = true
        testMessage = nil
        testFailed = false
        Task {
            let secret = password.isEmpty ? await model.password(for: candidate) : password
            guard !secret.isEmpty else {
                testMessage = "Enter the app password to test the connection."
                testFailed = true
                testing = false
                return
            }
            do {
                let folders = try await MailService.folders(for: candidate, password: secret)
                testMessage = "Connected. \(folders.count) mailbox\(folders.count == 1 ? "" : "es") found — \(folders.prefix(4).map(\.name).joined(separator: ", "))."
                testFailed = false
            } catch {
                testMessage = error.localizedDescription
                testFailed = true
            }
            testing = false
        }
    }

    private func save() {
        guard canSave else { return }
        var updated = account
        updated.email = updated.email.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.imapHost = updated.imapHost.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.smtpHost = updated.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.username = updated.username.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.displayName = updated.displayName
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if updated.username.isEmpty { updated.username = updated.email }
        if updated.displayName.isEmpty {
            updated.displayName = updated.email.split(separator: "@").first.map(String.init) ?? updated.email
        }
        model.saveAccount(updated, password: password.isEmpty ? nil : password)
        dismiss()
    }
}
