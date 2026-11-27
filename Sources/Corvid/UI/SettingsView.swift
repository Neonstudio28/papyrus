import SwiftUI

private enum SettingsTab: String, CaseIterable, Identifiable {
    case general, accounts, appearance, intelligence

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .accounts: return "Accounts"
        case .appearance: return "Appearance"
        case .intelligence: return "Intelligence"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "sliders-horizontal"
        case .accounts: return "at-sign"
        case .appearance: return "sun-moon"
        case .intelligence: return "sparkles"
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var preferences: Preferences
    @AppStorage("settings.selectedTab") private var storedTab: String = SettingsTab.general.rawValue
    @State private var tab: SettingsTab = .general

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            content
        }
        .frame(width: 760, height: 600)
        .onAppear { tab = SettingsTab(rawValue: storedTab) ?? .general }
        .onChange(of: tab) { _, newValue in storedTab = newValue.rawValue }
        .background(SettingsSurface())
        .background(SettingsWindowStyler().allowsHitTesting(false))
        .preferredColorScheme(preferences.colorScheme)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 9) {
                BrandMark(size: 22, color: Theme.ink(0.92))
                Text("Settings")
                    .font(Theme.ui(15, .semibold))
                    .foregroundStyle(Theme.text)
            }
            .padding(.top, 48)
            .padding(.horizontal, 16)
            .padding(.bottom, 18)

            ForEach(SettingsTab.allCases) { item in
                Button {
                    withAnimation(.easeOut(duration: 0.14)) { tab = item }
                } label: {
                    HStack(spacing: 9) {
                        LucideIcon(
                            name: item.symbol,
                            size: 13.5,
                            color: tab == item ? Theme.text : Theme.secondary
                        )
                        .frame(width: 18)
                        Text(item.title)
                            .font(Theme.ui(13, tab == item ? .medium : .regular))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(tab == item ? Theme.text : Theme.ink(0.62))
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Theme.ink(tab == item ? 0.075 : 0))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 8)
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2) {
                Text("Papurus Mail 1.0")
                    .font(Theme.ui(10.5))
                    .foregroundStyle(Theme.tertiary)
                Text("IMAP · SMTP · Keychain")
                    .font(Theme.ui(10.5))
                    .foregroundStyle(Theme.ink(0.28))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .frame(width: 188)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.shade(0.22))
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.hairline).frame(width: 1)
        }
    }

    @ViewBuilder
    private var content: some View {
        Group {
            switch tab {
            case .general:
                GeneralSettings()
            case .accounts:
                AccountsSettings()
            case .appearance:
                AppearanceSettings()
            case .intelligence:
                IntelligenceSettings()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.shade(0.06))
    }
}

// MARK: - Shared row builders

private func settingsHeader(_ title: String, _ subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
        Text(title)
            .font(Theme.ui(16, .semibold))
            .foregroundStyle(Theme.text)
        Text(subtitle)
            .font(Theme.ui(12))
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @EnvironmentObject private var preferences: Preferences

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 18) {
                settingsHeader("Mail", "How Papurus Mail fetches, opens and clears your mail.")

                VStack(spacing: 0) {
                    row("inbox", "Messages per folder", "Fetched on every sync") {
                        HStack(spacing: 8) {
                            Text("\(preferences.fetchLimit)")
                                .font(Theme.mono(12))
                                .foregroundStyle(Theme.secondary)
                            Stepper("", value: $preferences.fetchLimit, in: 20...200, step: 20)
                                .labelsHidden()
                        }
                    }
                    divider
                    row("mail-open", "Mark as read", "When you open a message") {
                        Toggle("", isOn: $preferences.markReadOnOpen)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .tint(Theme.warm)
                    }
                    divider
                    row("refresh-cw", "Auto refresh", "Check for new mail in the background") {
                        Picker("", selection: $preferences.autoRefreshMinutes) {
                            Text("Off").tag(0)
                            Text("1 min").tag(1)
                            Text("5 min").tag(5)
                            Text("15 min").tag(15)
                            Text("30 min").tag(30)
                            Text("1 hour").tag(60)
                        }
                        .labelsHidden()
                        .frame(width: 120)
                    }
                    divider
                    row("trash", "Confirm delete", "Ask before moving a message to Trash") {
                        Toggle("", isOn: $preferences.confirmDelete)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .tint(Theme.warm)
                    }
                }
                .settingsCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Keyboard")
                        .font(Theme.ui(13, .semibold))
                        .foregroundStyle(Theme.text)
                    shortcut("square-pen", "New message", "⌘N")
                    shortcut("refresh-cw", "Refresh", "⇧⌘R")
                    shortcut("search", "Search mail", "⌘F")
                    shortcut("sparkles", "Summarise message", "⇧⌘S")
                    shortcut("star", "Star message", "⇧⌘L")
                    shortcut("archive", "Archive message", "⇧⌘A")
                    shortcut("trash", "Move to Trash", "⌘⌫")
                    shortcut("settings", "Settings", "⌘,")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .settingsCard()
            }
            .padding(20)
        }
        .scrollIndicators(.never)
    }

    private func row<Content: View>(_ symbol: String, _ title: String, _ detail: String, @ViewBuilder control: () -> Content) -> some View {
        HStack(spacing: 12) {
            LucideIcon(name: symbol, size: 12.5, stroke: 1.9, color: Theme.tertiary)
                .frame(width: 17)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.ui(12.5))
                    .foregroundStyle(Theme.text)
                Text(detail)
                    .font(Theme.ui(11))
                    .foregroundStyle(Theme.tertiary)
            }
            Spacer(minLength: 10)
            control()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
    }

    private func shortcut(_ symbol: String, _ title: String, _ keys: String) -> some View {
        HStack(spacing: 8) {
            LucideIcon(name: symbol, size: 11.5, stroke: 1.9, color: Theme.tertiary)
                .frame(width: 15)
            Text(title)
                .font(Theme.ui(12))
                .foregroundStyle(Theme.secondary)
            Spacer()
            Text(keys)
                .font(Theme.mono(10.5))
                .foregroundStyle(Theme.tertiary)
                .padding(.horizontal, 7)
                .frame(height: 21)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Theme.ink(0.05))
                )
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 14)
    }
}

// MARK: - Accounts

private struct AccountsSettings: View {
    @EnvironmentObject private var model: MailModel
    @State private var editing: MailAccount?
    @State private var pendingDelete: MailAccount?

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 14) {
                settingsHeader("Accounts", "Connect any IMAP mailbox. Passwords are stored in the macOS Keychain and never leave this Mac.")

                if model.accounts.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No accounts yet")
                            .font(Theme.ui(13.5, .medium))
                            .foregroundStyle(Theme.text)
                        Text("Papurus Mail connects over IMAP, so any mailbox on any domain works — including self-hosted servers and mail aliases.")
                            .font(Theme.ui(12))
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.ink(0.035))
                    )
                }

                ForEach(model.accounts) { account in
                    accountRow(account)
                }

                Button {
                    editing = MailAccount(accentHex: MailModel.accentPalette[model.accounts.count % MailModel.accentPalette.count])
                } label: {
                    HStack(spacing: 8) {
                        LucideIcon(name: "plus", size: 12, stroke: 2.2, color: Theme.secondary)
                        Text("Add mailbox")
                            .font(Theme.ui(12.5, .medium))
                    }
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(20)
        }
        .scrollIndicators(.never)
        .sheet(item: $editing) { account in
            AccountEditor(account: account)
                .environmentObject(model)
        }
        .confirmationDialog(
            "Remove \(pendingDelete?.email ?? "account")?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove account", role: .destructive) {
                if let account = pendingDelete { model.deleteAccount(account) }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("Saved messages stay on the server. The password is deleted from your Keychain.")
        }
    }

    private func accountRow(_ account: MailAccount) -> some View {
        HStack(spacing: 12) {
            AccountAvatar(initials: account.initials, color: model.accent(for: account), size: 32)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(account.displayName.isEmpty ? account.email : account.displayName)
                        .font(Theme.ui(13, .medium))
                        .foregroundStyle(Theme.text)
                    if !account.isEnabled {
                        Text("Off")
                            .font(Theme.ui(9.5, .semibold))
                            .foregroundStyle(Theme.warm)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().strokeBorder(Theme.warm.opacity(0.4), lineWidth: 0.7)
                            )
                    }
                }
                Text("\(account.email)  ·  imap \(account.imapHost):\(account.imapPort)")
                    .font(Theme.ui(11))
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: Binding(
                get: { account.isEnabled },
                set: { value in
                    var updated = account
                    updated.isEnabled = value
                    model.saveAccount(updated, password: nil)
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)

            Button {
                editing = account
            } label: {
                LucideIcon(name: "pencil", size: 11.5, color: Theme.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Theme.ink(0.05))
                    )
            }
            .buttonStyle(.plain)
            .help("Edit mailbox")

            Button {
                pendingDelete = account
            } label: {
                LucideIcon(name: "trash", size: 11.5, color: Theme.tertiary)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Theme.ink(0.05))
                    )
            }
            .buttonStyle(.plain)
            .help("Remove account")
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.ink(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 0.8)
        )
    }
}

// MARK: - Intelligence

private struct IntelligenceSettings: View {
    @EnvironmentObject private var preferences: Preferences
    @State private var testing = false
    @State private var resultText: String?
    @State private var resultFailed = false
    @State private var keySaved = false

    private let presets: [(name: String, base: String, model: String)] = [
        ("OpenAI", "https://api.openai.com/v1", "gpt-4o-mini"),
        ("OpenRouter", "https://openrouter.ai/api/v1", "openai/gpt-4o-mini"),
        ("Groq", "https://api.groq.com/openai/v1", "llama-3.3-70b-versatile"),
        ("Ollama", "http://localhost:11434/v1", "llama3.2")
    ]

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 18) {
                settingsHeader("Mail summaries", "Any OpenAI-compatible chat completions endpoint works. The key is stored in your macOS Keychain and sent only to the endpoint you choose.")

                VStack(alignment: .leading, spacing: 8) {
                    MonoLabel(text: "Summary style")
                    HStack(spacing: 5) {
                        ForEach(["bullets", "brief", "detailed"], id: \.self) { style in
                            ChoiceChip(
                                title: style.capitalized,
                                isSelected: preferences.summaryStyle == style
                            ) {
                                preferences.summaryStyle = style
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    MonoLabel(text: "Provider preset")
                    HStack(spacing: 5) {
                        ForEach(presets, id: \.name) { preset in
                            ChoiceChip(
                                title: preset.name,
                                isSelected: preferences.aiBaseURL == preset.base
                            ) {
                                preferences.aiBaseURL = preset.base
                                preferences.aiModel = preset.model
                            }
                        }
                    }
                }

                field("Endpoint", text: $preferences.aiBaseURL, prompt: "https://api.openai.com/v1", secure: false)
                field("Model", text: $preferences.aiModel, prompt: "gpt-4o-mini", secure: false)
                field("API key", text: $preferences.aiKey, prompt: "sk-…", secure: true)

                HStack(spacing: 8) {
                    Button {
                        preferences.saveAPIKey()
                        keySaved = true
                        Task {
                            try? await Task.sleep(nanoseconds: 1_600_000_000)
                            keySaved = false
                        }
                    } label: {
                        Text(keySaved ? "Saved to Keychain" : "Save key")
                    }
                    .buttonStyle(SecondaryButtonStyle())

                    Button {
                        test()
                    } label: {
                        HStack(spacing: 6) {
                            if testing {
                                ProgressView().controlSize(.small)
                            } else {
                                LucideIcon(name: "zap", size: 10, color: Color(hex: "20150B"))
                            }
                            Text("Test summary")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(testing)

                    Spacer()
                }

                if let resultText {
                    VStack(alignment: .leading, spacing: 6) {
                        MonoLabel(
                            text: resultFailed ? "Failed" : "Summary preview",
                            color: resultFailed ? Theme.danger : Theme.mint
                        )
                        Text(resultText)
                            .font(Theme.ui(12))
                            .foregroundStyle(Theme.text.opacity(0.88))
                            .lineSpacing(3)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.ink(0.035))
                    )
                }
            }
            .padding(20)
        }
        .scrollIndicators(.never)
    }

    private func field(_ label: String, text: Binding<String>, prompt: String, secure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            MonoLabel(text: label)
            Group {
                if secure {
                    SecureField(prompt, text: text)
                } else {
                    TextField(prompt, text: text)
                }
            }
            .textFieldStyle(.plain)
            .font(Theme.ui(12.5))
            .padding(.horizontal, 10)
            .frame(height: 31)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Theme.ink(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 0.8)
            )
        }
    }

    private func test() {
        preferences.saveAPIKey()
        testing = true
        resultText = nil
        resultFailed = false
        let config = preferences.aiConfig()
        Task {
            do {
                let reply = try await Summarizer.summarize(
                    subject: "Q3 rollout",
                    sender: "Ari Sender <ari@example.com>",
                    body: "Hi — the Q3 rollout is confirmed for Tuesday. Please review the migration notes before Monday's standup and flag any blocking issues by end of day Friday.",
                    config: config
                )
                resultText = reply
                resultFailed = false
            } catch {
                resultText = error.localizedDescription
                resultFailed = true
            }
            testing = false
        }
    }
}

// MARK: - Appearance

private struct AppearanceSettings: View {
    @EnvironmentObject private var preferences: Preferences
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 18) {
                settingsHeader("Theme", "Graphite for late nights, paper for daylight. System follows the Mac.")

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 7) {
                        LucideIcon(name: "sun-moon", size: 12.5, color: Theme.secondary)
                        Text("Appearance")
                            .font(Theme.ui(12.5))
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text(Preferences.appearanceOptions.first { $0.id == preferences.appearance }?.name ?? "System")
                            .font(Theme.mono(11))
                            .foregroundStyle(Theme.tertiary)
                    }
                    HStack(spacing: 5) {
                        ForEach(Preferences.appearanceOptions, id: \.id) { option in
                            ChoiceChip(
                                title: option.name,
                                symbol: option.symbol,
                                isSelected: preferences.appearance == option.id
                            ) {
                                preferences.appearance = option.id
                            }
                        }
                    }
                }
                .padding(14)
                .settingsCard()

                settingsHeader(
                    "Backdrop",
                    colorScheme == .light
                        ? "The light theme replaces the character field with a warm paper wash. Switch to Dark to use the canvas."
                        : "The GradientASCII canvas drifts behind the window. Lower the brightness for a quieter finish."
                )

                VStack(spacing: 0) {
                    toggleRow(
                        "sparkles",
                        "Gradient ASCII",
                        "Animated character field behind the app",
                        $preferences.showASCII
                    )

                    if preferences.showASCII {
                        divider

                        VStack(alignment: .leading, spacing: 10) {
                            MonoLabel(text: "Shape")
                            HStack(spacing: 5) {
                                ForEach(Preferences.backdropShapes) { shape in
                                    ChoiceChip(
                                        title: shape.name,
                                        isSelected: preferences.backdropShape == shape.id
                                    ) {
                                        preferences.backdropShape = shape.id
                                    }
                                }
                            }

                            MonoLabel(text: "Palette")
                                .padding(.top, 2)

                            HStack(spacing: 6) {
                                ForEach(Preferences.backdropPalettes) { palette in
                                    paletteButton(palette)
                                }
                            }

                            HStack {
                                Text("Brightness")
                                    .font(Theme.ui(12.5))
                                    .foregroundStyle(Theme.text)
                                Spacer()
                                Text("\(Int(preferences.asciiIntensity * 100))%")
                                    .font(Theme.mono(11))
                                    .foregroundStyle(Theme.tertiary)
                            }
                            .padding(.top, 4)

                            Slider(value: $preferences.asciiIntensity, in: 0.15...1)
                                .tint(Theme.warm)

                            backdropPreview
                        }
                        .padding(14)
                    }
                }
                .settingsCard()

                settingsHeader("Reading", "Typography and density for the message list and reading pane.")

                VStack(spacing: 0) {
                    sliderRow(
                        "Reader text",
                        String(format: "%.1f pt", preferences.readerTextSize),
                        $preferences.readerTextSize,
                        11.5...17
                    )
                    divider
                    toggleRow(
                        "file-text",
                        "Compact list",
                        "Tighter rows with a single line of preview",
                        $preferences.compactList
                    )
                }
                .settingsCard()

                settingsHeader("Window", "Finishes for the window chrome.")

                VStack(spacing: 0) {
                    toggleRow(
                        "panel-left",
                        "Translucent sidebar",
                        "Let the window background show through the rail",
                        $preferences.sidebarTranslucent
                    )
                }
                .settingsCard()
            }
            .padding(20)
        }
        .scrollIndicators(.never)
    }

    private func sliderRow(
        _ title: String,
        _ value: String,
        _ binding: Binding<Double>,
        _ range: ClosedRange<Double>
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(Theme.ui(12.5))
                    .foregroundStyle(Theme.text)
                Spacer()
                Text(value)
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.tertiary)
            }
            Slider(value: binding, in: range)
                .tint(Theme.warm)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func toggleRow(
        _ symbol: String,
        _ title: String,
        _ detail: String,
        _ binding: Binding<Bool>
    ) -> some View {
        HStack(spacing: 12) {
            LucideIcon(name: symbol, size: 12.5, stroke: 1.9, color: Theme.tertiary)
                .frame(width: 17)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.ui(12.5))
                    .foregroundStyle(Theme.text)
                Text(detail)
                    .font(Theme.ui(11))
                    .foregroundStyle(Theme.tertiary)
            }
            Spacer()
            Toggle("", isOn: binding)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(Theme.warm)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 52)
    }

    private func paletteButton(_ palette: Preferences.BackdropPalette) -> some View {
        let selected = preferences.backdropPalette == palette.id
        return Button {
            preferences.backdropPalette = palette.id
        } label: {
            HStack(spacing: 5) {
                ForEach(Array(palette.colors.prefix(3)), id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex.replacingOccurrences(of: "#", with: "")))
                        .frame(width: 7, height: 7)
                }
                Text(palette.name)
                    .font(Theme.ui(11, .medium))
            }
            .foregroundStyle(Theme.ink(selected ? 0.92 : 0.58))
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Theme.ink(selected ? 0.08 : 0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        selected ? Theme.warm.opacity(0.32) : Theme.hairline,
                        lineWidth: 0.8
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var backdropPreview: some View {
        let colors = Preferences.palette(id: preferences.backdropPalette)
            .compactMap { Color(hex: $0.replacingOccurrences(of: "#", with: "")) }
        let glyphs = "  =+xX0S8#@   =+xX0S8#@   =+xX0S8#@   =+xX0S8#@  "

        return ZStack {
            if colorScheme == .light {
                // The light theme drops the character field for a paper wash, so
                // the preview shows what the window actually renders.
                LinearGradient(
                    colors: [Color(hex: "FBFAF7"), Theme.base],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Theme.warmFill.opacity(0.34), .clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 300
                )
            } else {
                LinearGradient(
                    colors: colors.isEmpty ? [Theme.card, Theme.base] : colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(0..<4, id: \.self) { _ in
                        Text(glyphs)
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(Theme.ink(0.30))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .clipped()
            }

            LinearGradient(
                colors: [Theme.shade(0.08), Theme.shade(0.48)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(height: 62)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 0.8)
        )
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 14)
    }
}
