import SwiftUI

struct Sidebar: View {
    @EnvironmentObject private var model: MailModel
    @EnvironmentObject private var preferences: Preferences
    @Environment(\.openSettings) private var openSettings
    @Binding var isVisible: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.top, 44)
                .padding(.horizontal, 14)

            newMessageButton
                .padding(.top, 16)
                .padding(.horizontal, 10)

            primaryNav
                .padding(.top, 16)
                .padding(.horizontal, 8)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        LucideIcon(name: "folder", size: 10, stroke: 2.2, color: Theme.tertiary)
                        Text("Mailboxes")
                            .font(Theme.ui(11, .semibold))
                            .foregroundStyle(Theme.tertiary)
                    }
                    .padding(.horizontal, 10)
                        .padding(.top, 20)
                        .padding(.bottom, 5)

                    ForEach(model.accounts) { account in
                        accountBlock(account)
                    }

                    if model.accounts.isEmpty {
                        emptyAccounts
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.always)
            .scrollIndicators(.never)
            .pullToRefresh(isRefreshing: model.isRefreshing) {
                await model.refreshEverything()
            }

            Spacer(minLength: 0)

            footer
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 10)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(RailSurface())
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Theme.hairline)
                .frame(width: 1)
        }
    }

    // MARK: Brand

    private var header: some View {
        HStack(spacing: 9) {
            BrandMark(size: 24, color: Theme.ink(0.95))

            Text("Papurus Mail")
                .font(Theme.ui(14, .semibold))
                .foregroundStyle(Theme.ink(0.95))

            Spacer(minLength: 4)

            Button {
                withAnimation(.smooth(duration: 0.22)) { isVisible = false }
            } label: {
                LucideIcon(name: "panel-left", size: 13, color: Theme.tertiary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Hide sidebar")
        }
    }

    // MARK: Compose

    private var newMessageButton: some View {
        Button {
            model.composeNew()
        } label: {
            HStack(spacing: 8) {
                LucideIcon(name: "square-pen", size: 13, stroke: 2.2, color: Theme.onAccent)
                Text("New Message")
                    .font(Theme.ui(13, .semibold))
                    .foregroundStyle(Theme.onAccent)

                Spacer(minLength: 4)

                Text("⌘N")
                    .font(Theme.ui(10.5))
                    .foregroundStyle(Theme.shade(0.42))
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.warmFill)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Primary navigation

    private var primaryNav: some View {
        VStack(spacing: 1) {
            SidebarNavRow(
                title: "Inbox",
                symbol: "inbox",
                count: unifiedUnread,
                isSelected: model.selection.isUnified && model.listFilter != .flagged
            ) {
                model.listFilter = .all
                model.select(.unified)
            }

            SidebarNavRow(
                title: "Starred",
                symbol: "star",
                count: starredCount,
                isSelected: model.selection.isUnified && model.listFilter == .flagged
            ) {
                model.select(.unified)
                model.listFilter = .flagged
            }

            SidebarNavRow(
                title: "Drafts",
                symbol: "square-pen",
                count: 0,
                isSelected: false
            ) {
                openDrafts()
            }
        }
    }

    private var unifiedUnread: Int {
        let total = model.folders.values
            .flatMap { $0 }
            .filter { $0.role == .inbox }
            .reduce(0) { $0 + $1.unread }
        return total > 0 ? total : model.messages.filter(\.isUnread).count
    }

    private var starredCount: Int {
        model.messages.filter(\.isFlagged).count
    }

    private func openDrafts() {
        for account in model.accounts {
            if let drafts = (model.folders[account.id] ?? []).first(where: { $0.role == .drafts }) {
                model.select(.folder(accountID: account.id, path: drafts.path, name: drafts.name))
                return
            }
        }
        model.status = "No Drafts folder was found on your accounts."
    }

    // MARK: Mailboxes

    private func accountBlock(_ account: MailAccount) -> some View {
        let unread = (model.folders[account.id] ?? [])
            .filter { $0.role == .inbox }
            .reduce(0) { $0 + $1.unread }
        return VStack(alignment: .leading, spacing: 1) {
            Button {
                model.select(.folder(accountID: account.id, path: "INBOX", name: "Inbox"))
            } label: {
                HStack(spacing: 8) {
                    AccountAvatar(
                        initials: account.initials,
                        color: model.accent(for: account),
                        size: 19
                    )
                    Text(account.displayName.isEmpty ? account.email : account.displayName)
                        .font(Theme.ui(12.5, .medium))
                        .foregroundStyle(Theme.ink(0.86))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if unread > 0 {
                        Text("\(unread)")
                            .font(Theme.mono(11))
                            .foregroundStyle(Theme.tertiary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Edit mailbox") { model.editAccount(account) }
                Button("Refresh") { Task { await model.refresh() } }
            }

            ForEach(visibleFolders(for: account)) { folder in
                folderRow(folder, accent: model.accent(for: account))
            }
        }
        .padding(.top, 7)
    }

    private func visibleFolders(for account: MailAccount) -> [MailFolder] {
        let list = model.folders[account.id] ?? []
        if list.isEmpty {
            return [MailFolder(accountID: account.id, path: "INBOX", name: "Inbox", role: .inbox)]
        }
        return list
    }

    private func folderRow(_ folder: MailFolder, accent: Color) -> some View {
        let selected: Bool = {
            if case .folder(let id, let path, _) = model.selection {
                return id == folder.accountID && path == folder.path
            }
            return false
        }()

        return Button {
            model.select(.folder(accountID: folder.accountID, path: folder.path, name: folder.name))
        } label: {
            HStack(spacing: 8) {
                LucideIcon(
                    name: folder.role.symbol,
                    size: 12.5,
                    color: selected ? Theme.warm : Theme.tertiary
                )
                .frame(width: 16)
                Text(folder.name)
                    .font(Theme.ui(12.5, selected ? .medium : .regular))
                    .foregroundStyle(Theme.ink(selected ? 0.94 : 0.66))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if folder.unread > 0 {
                    Text("\(folder.unread)")
                        .font(Theme.mono(11, .medium))
                        .foregroundStyle(selected ? Theme.warm : Theme.tertiary)
                }
            }
            .padding(.leading, 26)
            .padding(.trailing, 9)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Theme.ink(selected ? 0.065 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var emptyAccounts: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("No mailboxes yet.")
                .font(Theme.ui(12))
                .foregroundStyle(Theme.secondary)
            Text("Add any IMAP account, including your own domain.")
                .font(Theme.ui(11))
                .foregroundStyle(Theme.tertiary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.addAccount()
            } label: {
                HStack(spacing: 5) {
                    LucideIcon(name: "plus", size: 10, stroke: 2.2, color: Theme.warm)
                    Text("Add account")
                        .font(Theme.ui(11.5, .medium))
                }
                .foregroundStyle(Theme.warm)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(model.accounts.isEmpty ? Theme.tertiary : Theme.mint)
                .frame(width: 6, height: 6)

            VStack(alignment: .leading, spacing: 1) {
                Text(model.accounts.isEmpty ? "No mailboxes" : mailboxTitle)
                    .font(Theme.ui(11.5, .medium))
                    .foregroundStyle(Theme.ink(0.82))
                    .lineLimit(1)
                Text(statusDetail)
                    .font(Theme.ui(10.5))
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                openSettings()
            } label: {
                LucideIcon(name: "settings", size: 13, color: Theme.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Theme.ink(0.05))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")
        }
        .padding(.horizontal, 4)
    }

    private var mailboxTitle: String {
        let count = model.accounts.count
        return "\(count) mailbox\(count == 1 ? "" : "es")"
    }

    private var statusDetail: String {
        guard !model.accounts.isEmpty else { return "Add an account to start" }
        if let last = model.lastSynced {
            return "Synced \(TimeLabel.compact(last).lowercased())"
        }
        return "Ready to sync"
    }
}

private struct SidebarNavRow: View {
    var title: String
    var symbol: String
    var count: Int
    var isSelected: Bool
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                LucideIcon(
                    name: symbol,
                    size: 13.5,
                    color: isSelected ? Theme.text : Theme.secondary
                )
                .frame(width: 18)
                Text(title)
                    .font(Theme.ui(13, isSelected ? .medium : .regular))
                    .foregroundStyle(Theme.ink(isSelected ? 0.94 : 0.68))
                Spacer(minLength: 4)
                if count > 0 {
                    Text("\(count)")
                        .font(Theme.mono(11, .medium))
                        .foregroundStyle(isSelected ? Theme.warm : Theme.tertiary)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Theme.ink(isSelected ? 0.07 : (hovering ? 0.035 : 0)))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}
