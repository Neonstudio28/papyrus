import SwiftUI

@main
struct PalmApp: App {
    @StateObject private var model = MailModel()
    @ObservedObject private var preferences = Preferences.shared

    init() {
        FontLoader.register()
    }

    var body: some Scene {
        WindowGroup("Papurus Mail") {
            RootView()
                .environmentObject(model)
                .environmentObject(preferences)
                .preferredColorScheme(preferences.colorScheme)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1340, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Message") { model.composeNew() }
                    .keyboardShortcut("n", modifiers: .command)
            }
            CommandMenu("Message") {
                Button("Reply") {
                    if let message = model.selectedMessage { model.reply(to: message) }
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("Reply All") {
                    if let message = model.selectedMessage { model.replyAll(to: message) }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Button("Forward") {
                    if let message = model.selectedMessage { model.forward(message) }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])

                Button("Summarise") {
                    if let message = model.selectedMessage { model.summarize(message) }
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Divider()

                Button("Star") {
                    if let message = model.selectedMessage { model.toggleStar(message) }
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])

                Button("Mark as Unread") {
                    if let message = model.selectedMessage { model.markUnread(message) }
                }
                .keyboardShortcut("u", modifiers: [.command, .shift])

                if let message = model.selectedMessage {
                    if model.canArchive(message) {
                        Button("Archive") { model.archive(message) }
                            .keyboardShortcut("a", modifiers: [.command, .shift])
                    }
                    Button("Move to Spam") { model.moveToSpam(message) }
                        .keyboardShortcut("j", modifiers: [.command, .shift])
                    Button("Move to Trash") { model.requestDelete(message) }
                        .keyboardShortcut(.delete, modifiers: .command)
                }

                Divider()

                Button("Next Message") { model.selectNextMessage() }
                    .keyboardShortcut(.downArrow, modifiers: .command)

                Button("Previous Message") { model.selectPreviousMessage() }
                    .keyboardShortcut(.upArrow, modifiers: .command)

                Divider()

                Button("Search Mail") {
                    NotificationCenter.default.post(name: .focusSearch, object: nil)
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Refresh") {
                    Task { await model.refresh() }
                }
                .keyboardShortcut("r", modifiers: [.command, .option])
            }
        }

        Settings {
            SettingsView()
                .environmentObject(model)
                .environmentObject(preferences)
                .preferredColorScheme(preferences.colorScheme)
        }
    }
}