import AppKit
import Foundation
import SwiftUI
import UserNotifications

@MainActor
final class MailModel: ObservableObject {
    @Published private(set) var accounts: [MailAccount] = []
    @Published private(set) var folders: [UUID: [MailFolder]] = [:]
    @Published private(set) var messages: [MailMessage] = []
    @Published private(set) var bodies: [String: String] = [:]
    @Published private(set) var attachments: [String: [MailAttachment]] = [:]
    @Published private(set) var summaries: [String: String] = [:]
    @Published private(set) var loadingBodyID: String?
    @Published private(set) var summarizingID: String?
    @Published private(set) var lastSynced: Date?
    @Published var selection: FolderSelection = .unified
    @Published var selectedMessageID: String?
    @Published var searchText: String = ""
    @Published var draft: Draft?
    @Published var accountEditor: MailAccount?
    @Published var status: String?
    @Published var isRefreshing = false
    @Published var listFilter: MessageFilter = .all
    @Published var pendingDelete: MailMessage?

    let preferences = Preferences.shared
    private let store = AccountStore()
    private var hasBootstrapped = false
    private var loadingBodies: Set<String> = []
    /// Passwords read once per launch. Every refresh, open, flag change and send
    /// used to hit the Keychain again, so a rejected or prompting item made the
    /// app look broken in the middle of ordinary use.
    private var passwordCache: [UUID: String] = [:]
    private var passwordReads: [UUID: Task<String, Never>] = [:]
    private var refreshLoop: Task<Void, Never>?
    private var notificationsAllowed = false
    private var notificationBaselineReady = false
    private var seenMessageIDs: Set<String> = []

    static let accentPalette = ["9B8CFF", "F2B25C", "6FC8B0", "7FC8FF", "F08A8A", "C7E07A"]

    init() {
        if DemoMail.isEnabled {
            accounts = DemoMail.accounts
            folders = DemoMail.folders
            messages = DemoMail.messages(for: selection.path)
            bodies = DemoMail.bodies
            lastSynced = Date()
            return
        }
        accounts = store.load()
    }

    // MARK: Derived state

    var visibleMessages: [MailMessage] {
        let filtered = messages.filter { message in
            // Keep the open message in the list so it doesn't vanish the moment
            // opening it marks it read while a filter is active.
            if message.id == selectedMessageID { return true }
            switch listFilter {
            case .all: return true
            case .unread: return message.isUnread
            case .flagged: return message.isFlagged
            }
        }
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return filtered }
        return filtered.filter {
            $0.subject.lowercased().contains(query)
                || $0.from.display.lowercased().contains(query)
                || $0.from.email.lowercased().contains(query)
                || $0.snippet.lowercased().contains(query)
        }
    }

    var selectedMessage: MailMessage? {
        guard let id = selectedMessageID else { return nil }
        return messages.first { $0.id == id }
    }

    var selectedBody: String? {
        guard let id = selectedMessageID else { return nil }
        return bodies[id]
    }

    var isLoadingSelectedBody: Bool {
        guard let id = selectedMessageID else { return false }
        return loadingBodyID == id
    }

    var unreadCount: Int {
        messages.filter(\.isUnread).count
    }

    func account(_ id: UUID) -> MailAccount? {
        accounts.first { $0.id == id }
    }

    /// Reads Keychain off the main actor and coalesces concurrent reads. A
    /// synchronous read can leave a hidden access prompt spinning the inbox
    /// forever; parallel refresh paths must share the same pending read.
    func password(for account: MailAccount) async -> String {
        if let cached = passwordCache[account.id] { return cached }
        if let existing = passwordReads[account.id] { return await existing.value }

        let key = account.id.uuidString
        let read = Task.detached(priority: .userInitiated) {
            Keychain.read(key) ?? ""
        }
        passwordReads[account.id] = read
        let value = await read.value
        passwordReads[account.id] = nil
        if !value.isEmpty { passwordCache[account.id] = value }
        return value
    }

    func accent(for account: MailAccount) -> Color {
        Color(hex: account.accentHex)
    }

    // MARK: Lifecycle

    func bootstrap() async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true
        if DemoMail.isEnabled {
            selectedMessageID = messages.first?.id
            return
        }
        startAutoRefresh()
        Task {
            notificationsAllowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        }
        guard !accounts.isEmpty else { return }
        async let folderLoad: Void = loadFolders()
        async let initialRefresh: Void = refresh()
        _ = await (folderLoad, initialRefresh)
    }

    /// The timer is owned by the model, not by a view task: a view task is
    /// cancelled whenever SwiftUI rebuilds its identity, which silently stopped
    /// new mail from ever being fetched after launch.
    func startAutoRefresh() {
        guard refreshLoop == nil else { return }
        refreshLoop = Task { [weak self] in
            await self?.autoRefreshLoop()
        }
    }

    func loadFolders(force: Bool = false) async {
        var updated: [UUID: [MailFolder]] = [:]
        var failure: String?
        var pending: [(account: MailAccount, password: String)] = []

        for account in accounts {
            let password = await password(for: account)
            guard !password.isEmpty else {
                // Silently skipping here is what made a failed Keychain read look
                // like an empty mailbox with no explanation.
                if failure == nil {
                    failure = "No password is stored for \(account.email). Open Settings and re-enter it."
                }
                continue
            }
            if !force, let existing = folders[account.id], !existing.isEmpty {
                updated[account.id] = existing
            } else {
                pending.append((account, password))
            }
        }

        await withTaskGroup(of: (UUID, [MailFolder]?, String?).self) { group in
            for (account, password) in pending {
                group.addTask {
                    do {
                        let list = try await MailService.folders(for: account, password: password)
                        return (account.id, list, nil)
                    } catch {
                        return (account.id, nil, error.localizedDescription)
                    }
                }
            }
            for await (id, list, error) in group {
                if let list {
                    updated[id] = list
                } else if failure == nil, let error {
                    let email = accounts.first { $0.id == id }?.email ?? "Account"
                    failure = "\(email): \(error)"
                }
            }
        }

        folders = updated
        if let failure { status = failure }
        updateDockBadge()
    }

    // MARK: Syncing

    func refresh() async {
        guard !isRefreshing, !accounts.isEmpty else { return }
        if DemoMail.isEnabled {
            messages = DemoMail.messages(for: selection.path)
            lastSynced = Date()
            if selectedMessageID == nil || !messages.contains(where: { $0.id == selectedMessageID }) {
                selectedMessageID = messages.first?.id
            }
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }
        status = nil

        var targets: [MailAccount] = []
        if selection.isUnified {
            targets = accounts.filter(\.isEnabled)
        } else if let id = selection.accountID, let account = account(id) {
            targets = [account]
        }
        let mailbox = selection.path

        var collected: [MailMessage] = []
        var failure: String?
        var credentials: [(MailAccount, String)] = []
        for account in targets {
            let password = await password(for: account)
            if !password.isEmpty { credentials.append((account, password)) }
        }
        if credentials.isEmpty, let first = targets.first {
            // Previously this fell through to an empty list with no message at
            // all, which reads as "the app is broken" rather than "no password".
            status = "No password is stored for \(first.email). Open Settings and re-enter it."
            return
        }

        await withTaskGroup(of: Result<[MailMessage], Error>.self) { group in
            for (account, password) in credentials {
                group.addTask {
                    do {
                        let list = try await MailService.messages(
                            for: account,
                            password: password,
                            mailbox: mailbox,
                            limit: max(20, self.preferences.fetchLimit)
                        )
                        return .success(list)
                    } catch {
                        return .failure(error)
                    }
                }
            }
            for await result in group {
                switch result {
                case .success(let list): collected.append(contentsOf: list)
                case .failure(let error): failure = error.localizedDescription
                }
            }
        }

        messages = collected.sorted { $0.date > $1.date }
        lastSynced = Date()
        if let failure, collected.isEmpty {
            status = failure
        }
        if selectedMessageID == nil || !messages.contains(where: { $0.id == selectedMessageID }) {
            selectedMessageID = messages.first?.id
        }
        preloadSelectedBody()
        syncFolderCounts()
        updateDockBadge()
        notifyNewMessagesIfNeeded()
    }

    /// The first successful inbox load is the baseline; only unread messages
    /// appearing after that point produce a local notification. This avoids a
    /// burst of notifications for mail that already existed when the app opened.
    private func notifyNewMessagesIfNeeded() {
        let currentIDs = Set(messages.map(\.id))
        defer { seenMessageIDs.formUnion(currentIDs) }
        guard selection.isUnified || selection.path.caseInsensitiveCompare("INBOX") == .orderedSame else { return }
        guard notificationBaselineReady else {
            notificationBaselineReady = true
            return
        }
        guard notificationsAllowed else { return }

        let fresh = messages.filter { $0.isUnread && !seenMessageIDs.contains($0.id) }
        guard !fresh.isEmpty else { return }
        let content = UNMutableNotificationContent()
        if fresh.count == 1, let message = fresh.first {
            content.title = message.subject
            content.body = "\(message.from.display)\n\(message.snippet)"
        } else {
            content.title = "\(fresh.count) new messages"
            content.body = fresh.prefix(3).map { "\($0.from.display): \($0.subject)" }.joined(separator: "\n")
        }
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    /// Mailbox counts and the folder on screen, so a pull in the mailbox rail
    /// updates the unread badges as well as the list.
    func refreshEverything() async {
        await loadFolders(force: true)
        await refresh()
    }

    func select(_ newSelection: FolderSelection) {
        guard newSelection != selection else { return }
        selection = newSelection
        selectedMessageID = nil
        if DemoMail.isEnabled {
            messages = DemoMail.messages(for: newSelection.path)
            selectedMessageID = messages.first?.id
            return
        }
        messages = []
        Task { await refresh() }
    }

    // MARK: Reading

    /// Automatic selection displays the message immediately, so it must load
    /// its body too; otherwise the reader can sit on a permanent placeholder
    /// even though no fetch was ever started.
    private func preloadSelectedBody() {
        guard let id = selectedMessageID,
              let message = messages.first(where: { $0.id == id }),
              bodies[id] == nil else { return }
        Task { await loadBody(message) }
    }

    func selectNextMessage() {
        let list = visibleMessages
        guard let id = selectedMessageID,
              let index = list.firstIndex(where: { $0.id == id }),
              list.indices.contains(index + 1) else { return }
        open(list[index + 1])
    }

    func selectPreviousMessage() {
        let list = visibleMessages
        guard let id = selectedMessageID,
              let index = list.firstIndex(where: { $0.id == id }),
              list.indices.contains(index - 1) else { return }
        open(list[index - 1])
    }

    func open(_ message: MailMessage) {
        selectedMessageID = message.id
        if bodies[message.id] == nil {
            Task { await loadBody(message) }
        }
        if message.isUnread, preferences.markReadOnOpen {
            markRead(message)
        }
    }

    func loadBody(_ message: MailMessage) async {
        guard bodies[message.id] == nil, !loadingBodies.contains(message.id) else { return }
        guard let account = account(message.accountID) else { return }
        loadingBodies.insert(message.id)
        loadingBodyID = message.id
        defer {
            loadingBodies.remove(message.id)
            if loadingBodyID == message.id { loadingBodyID = nil }
        }
        do {
            let content = try await MailService.body(
                for: account,
                password: await password(for: account),
                mailbox: message.folderPath,
                uid: message.uid
            )
            bodies[message.id] = content.text.isEmpty ? "This message has no readable text body." : content.text
            attachments[message.id] = content.attachments
        } catch {
            bodies[message.id] = "Could not load this message.\n\n\(error.localizedDescription)"
        }
    }

    func markRead(_ message: MailMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[index].isUnread = false
        syncFolderCounts()
        updateDockBadge()
        guard let account = account(message.accountID) else { return }
        Task {
            let password = await self.password(for: account)
            try? await MailService.markRead(
                account: account,
                password: password,
                mailbox: message.folderPath,
                uid: message.uid
            )
        }
    }

    // MARK: Message actions

    func archiveFolder(for accountID: UUID) -> MailFolder? {
        folders[accountID]?.first { $0.role == .archive }
    }

    func trashFolder(for accountID: UUID) -> MailFolder? {
        folders[accountID]?.first { $0.role == .trash }
    }

    func spamFolder(for accountID: UUID) -> MailFolder? {
        folders[accountID]?.first { $0.role == .spam }
    }

    func moveToSpam(_ message: MailMessage) {
        guard let spam = spamFolder(for: message.accountID) else {
            status = "This account has no Spam folder."
            return
        }
        performMove(message, to: spam)
    }

    func move(_ message: MailMessage, to folder: MailFolder) {
        performMove(message, to: folder)
    }

    func movableFolders(for message: MailMessage) -> [MailFolder] {
        (folders[message.accountID] ?? []).filter { $0.path != message.folderPath }
    }

    func canArchive(_ message: MailMessage) -> Bool {
        archiveFolder(for: message.accountID) != nil
    }

    func isInTrash(_ message: MailMessage) -> Bool {
        guard let trash = trashFolder(for: message.accountID) else { return false }
        return message.folderPath == trash.path
    }

    var pendingDeleteIsPermanent: Bool {
        pendingDelete.map(isInTrash) ?? false
    }

    func toggleStar(_ message: MailMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        let enabled = !messages[index].isFlagged
        messages[index].isFlagged = enabled
        guard let account = account(message.accountID) else { return }
        Task {
            let password = await self.password(for: account)
            do {
                try await MailService.setFlag(
                    account: account,
                    password: password,
                    mailbox: message.folderPath,
                    uid: message.uid,
                    flag: "\\Flagged",
                    enabled: enabled
                )
            } catch {
                status = error.localizedDescription
            }
        }
    }

    func markUnread(_ message: MailMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[index].isUnread = true
        syncFolderCounts()
        updateDockBadge()
        guard let account = account(message.accountID) else { return }
        Task {
            let password = await self.password(for: account)
            do {
                try await MailService.setFlag(
                    account: account,
                    password: password,
                    mailbox: message.folderPath,
                    uid: message.uid,
                    flag: "\\Seen",
                    enabled: false
                )
                status = "Marked as unread"
            } catch {
                status = error.localizedDescription
            }
        }
    }

    func archive(_ message: MailMessage) {
        guard archiveFolder(for: message.accountID) != nil else {
            status = "This account has no Archive folder."
            return
        }
        guard let destination = archiveFolder(for: message.accountID) else { return }
        performMove(message, to: destination)
    }

    func requestDelete(_ message: MailMessage) {
        if preferences.confirmDelete {
            pendingDelete = message
        } else {
            delete(message)
        }
    }

    func confirmPendingDelete() {
        guard let message = pendingDelete else { return }
        pendingDelete = nil
        delete(message)
    }

    func delete(_ message: MailMessage) {
        guard let account = account(message.accountID) else { return }
        guard let trash = trashFolder(for: message.accountID) else {
            status = "This account has no Trash folder."
            return
        }
        if message.folderPath == trash.path {
            permanentlyDelete(message, account: account)
        } else {
            performMove(message, to: trash)
        }
    }

    private func permanentlyDelete(_ message: MailMessage, account: MailAccount) {
        messages.removeAll { $0.id == message.id }
        if selectedMessageID == message.id { selectedMessageID = messages.first?.id }
        syncFolderCounts()
        updateDockBadge()
        Task {
            let password = await self.password(for: account)
            do {
                try await MailService.deletePermanently(
                    account: account,
                    password: password,
                    mailbox: message.folderPath,
                    uid: message.uid
                )
                status = "Message deleted"
                await refresh()
            } catch {
                status = error.localizedDescription
                await refresh()
            }
        }
    }

    private func performMove(_ message: MailMessage, to destination: MailFolder) {
        guard let account = account(message.accountID) else { return }
        messages.removeAll { $0.id == message.id }
        if selectedMessageID == message.id { selectedMessageID = messages.first?.id }
        syncFolderCounts()
        updateDockBadge()
        Task {
            let password = await self.password(for: account)
            do {
                try await MailService.move(
                    account: account,
                    password: password,
                    mailbox: message.folderPath,
                    uid: message.uid,
                    destination: destination.path
                )
                status = "Moved to \(destination.name)"
                await refresh()
            } catch {
                status = error.localizedDescription
                await refresh()
            }
        }
    }

    private func syncFolderCounts() {
        guard case .folder(let id, let path, _) = selection,
              var list = folders[id],
              let index = list.firstIndex(where: { $0.path == path }) else { return }
        list[index].unread = messages.filter(\.isUnread).count
        list[index].total = messages.count
        folders[id] = list
    }

    private func updateDockBadge() {
        let total = folders.values
            .flatMap { $0 }
            .filter { $0.role == .inbox }
            .reduce(0) { $0 + $1.unread }
        let display = folders.isEmpty ? messages.filter(\.isUnread).count : total
        NSApp.dockTile.badgeLabel = display > 0 ? "\(display)" : nil
    }

    func autoRefreshLoop() async {
        while !Task.isCancelled {
            let minutes = preferences.autoRefreshMinutes
            guard minutes > 0 else { return }
            do {
                try await Task.sleep(nanoseconds: UInt64(minutes) * 60 * 1_000_000_000)
            } catch {
                return
            }
            if Task.isCancelled { return }
            if DemoMail.isEnabled { continue }
            await refresh()
        }
    }

    // MARK: Summarising

    func summarize(_ message: MailMessage) {
        guard summarizingID == nil else { return }
        summarizingID = message.id
        Task {
            defer { summarizingID = nil }
            let config = preferences.aiConfig()
            guard config.isReady else {
                status = "Add your API key in Settings → Intelligence."
                return
            }
            var text = bodies[message.id] ?? ""
            if text.isEmpty {
                await loadBody(message)
                text = bodies[message.id] ?? ""
            }
            guard !text.isEmpty else {
                status = "Nothing to summarise in this message yet."
                return
            }
            do {
                let summary = try await Summarizer.summarize(
                    subject: message.subject,
                    sender: message.from.display,
                    body: text,
                    config: config,
                    style: preferences.summaryStyle
                )
                summaries[message.id] = summary
            } catch {
                status = error.localizedDescription
            }
        }
    }

    // MARK: Sending

    func composeNew() {
        guard let account = accounts.first(where: \.isEnabled) ?? accounts.first else {
            status = "Add an account in Settings before composing."
            return
        }
        if DemoMail.isEnabled {
            draft = Draft(
                accountID: account.id,
                to: "mira@okafor.coffee",
                cc: "",
                subject: "Re: Roast schedule for the 24th",
                body: "Mira,\n\nThursday at eight works. Keep the roaster warm and I will listen to the lighter profile before we lock it in.\n\nAda"
            )
            return
        }
        draft = Draft(
            accountID: account.id,
            to: "",
            cc: "",
            subject: "",
            body: account.signature.isEmpty ? "" : "\n\n\(account.signature)"
        )
    }

    private func quotedOriginal(_ message: MailMessage) -> String {
        let body = bodies[message.id] ?? ""
        let quoted = body.split(separator: "\n", omittingEmptySubsequences: false)
            .map { "> \($0)" }
            .joined(separator: "\n")
        let stamp = message.date.formatted(date: .abbreviated, time: .shortened)
        return "\n\nOn \(stamp), \(message.from.display) wrote:\n\(quoted)"
    }

    func reply(to message: MailMessage) {
        reply(to: message, includeAll: false)
    }

    func replyAll(to message: MailMessage) {
        reply(to: message, includeAll: true)
    }

    private func reply(to message: MailMessage, includeAll: Bool) {
        guard let account = account(message.accountID) else { return }
        let subject = message.subject.lowercased().hasPrefix("re:")
            ? message.subject
            : "Re: \(message.subject)"
        var cc: [String] = []
        if includeAll {
            let own = account.email.lowercased()
            var seen: Set<String> = []
            cc = (message.to + message.cc)
                .map(\.email)
                .filter { !$0.isEmpty && $0.lowercased() != own && $0.lowercased() != message.from.email.lowercased() }
                .filter { seen.insert($0.lowercased()).inserted }
        }
        draft = Draft(
            accountID: account.id,
            to: message.from.email,
            cc: cc.joined(separator: ", "),
            subject: subject,
            body: quotedOriginal(message)
        )
    }

    func forward(_ message: MailMessage) {
        guard let account = account(message.accountID) else { return }
        let subject = message.subject.lowercased().hasPrefix("fwd:")
            ? message.subject
            : "Fwd: \(message.subject)"
        let body = bodies[message.id] ?? ""
        let stamp = message.date.formatted(date: .abbreviated, time: .shortened)
        draft = Draft(
            accountID: account.id,
            subject: subject,
            body: "\n\n---------- Forwarded message ----------\nFrom: \(message.from.display) <\(message.from.email)>\nDate: \(stamp)\nSubject: \(message.subject)\n\n\(body)",
            attachments: (attachments[message.id] ?? []).map {
                DraftAttachment(filename: $0.filename, contentType: $0.contentType, data: $0.data)
            }
        )
    }

    func send(_ draft: Draft) async throws {
        guard let account = account(draft.accountID) else {
            throw MailError.server("Choose an account to send from.")
        }
        try await MailService.send(
            draft: draft,
            account: account,
            password: await password(for: account)
        )
        self.draft = nil
        await refresh()
    }

    // MARK: Account management

    func addAccount() {
        let accent = Self.accentPalette[accounts.count % Self.accentPalette.count]
        accountEditor = MailAccount(accentHex: accent)
    }

    func editAccount(_ account: MailAccount) {
        accountEditor = account
    }

    func saveAccount(_ account: MailAccount, password: String?) {
        if let password, !password.isEmpty {
            if Keychain.write(password, for: account.id.uuidString) {
                passwordCache[account.id] = password
            } else {
                status = "macOS refused to store the password for \(account.email). Re-enter it in Settings."
            }
        }
        if let index = accounts.firstIndex(where: { $0.id == account.id }) {
            accounts[index] = account
        } else {
            accounts.append(account)
        }
        store.save(accounts)
        Task {
            do {
                folders[account.id] = try await MailService.folders(
                    for: account,
                    password: await self.password(for: account)
                )
            } catch {
                status = error.localizedDescription
            }
            await refresh()
        }
    }

    func deleteAccount(_ account: MailAccount) {
        accounts.removeAll { $0.id == account.id }
        folders[account.id] = nil
        passwordCache[account.id] = nil
        Keychain.delete(account.id.uuidString)
        store.save(accounts)
        if selection.accountID == account.id {
            select(.unified)
        }
    }

    func reorderAccent(for account: MailAccount) {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        let current = Self.accentPalette.firstIndex(of: accounts[index].accentHex) ?? 0
        accounts[index].accentHex = Self.accentPalette[(current + 1) % Self.accentPalette.count]
        store.save(accounts)
    }
}
