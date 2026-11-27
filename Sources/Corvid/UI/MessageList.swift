import SwiftUI

struct MessageList: View {
    @EnvironmentObject private var model: MailModel
    @EnvironmentObject private var preferences: Preferences

    var body: some View {
        VStack(spacing: 0) {
            header
            filterBar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            content
        }
        .background(Theme.list.opacity(0.94))
    }

    private var title: String {
        model.accounts.isEmpty ? "Messages" : model.selection.title
    }

    private var header: some View {
        HStack(spacing: 7) {
            Text(title)
                .font(Theme.ui(13.5, .semibold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
            if !model.messages.isEmpty {
                Text("\(model.messages.count)")
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.tertiary)
            }
            Spacer(minLength: 6)
            if model.isRefreshing {
                ProgressView()
                    .controlSize(.mini)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var filterBar: some View {
        HStack(spacing: 2) {
            ForEach(MessageFilter.allCases) { filter in
                FilterSegment(
                    title: filter.title,
                    symbol: filter.symbol,
                    count: count(for: filter),
                    isSelected: model.listFilter == filter
                ) {
                    withAnimation(.easeOut(duration: 0.14)) {
                        model.listFilter = filter
                    }
                }
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.ink(0.045))
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    private func count(for filter: MessageFilter) -> Int {
        switch filter {
        case .all: return model.messages.count
        case .unread: return model.messages.filter(\.isUnread).count
        case .flagged: return model.messages.filter(\.isFlagged).count
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.accounts.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Nothing to sync")
                    .font(Theme.ui(12.5, .medium))
                    .foregroundStyle(Theme.secondary)
                Text("Add an account to start reading mail.")
                    .font(Theme.ui(11))
                    .foregroundStyle(Theme.tertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)
        } else if model.visibleMessages.isEmpty {
            // A scroll view even when empty, so the folder can be pulled to
            // refresh. The content takes the column's exact height and the
            // bounce keeps working because it no longer depends on size.
            ScrollView(.vertical) {
                VStack(spacing: 9) {
                    LucideIcon(name: emptySymbol, size: 20, stroke: 1.5, color: Theme.tertiary)
                    Text(emptyTitle)
                        .font(Theme.ui(12))
                        .foregroundStyle(Theme.secondary)
                    Text("Pull down to check again")
                        .font(Theme.ui(10.5))
                        .foregroundStyle(Theme.tertiary)
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity)
                .containerRelativeFrame(.vertical, alignment: .center)
            }
            .scrollBounceBehavior(.always)
            .scrollIndicators(.never)
            .pullToRefresh(isRefreshing: model.isRefreshing) {
                await model.refresh()
            }
        } else {
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(model.visibleMessages.enumerated()), id: \.element.id) { index, message in
                        MessageRow(
                            message: message,
                            isSelected: model.selectedMessageID == message.id,
                            accent: model.accent(for: model.account(message.accountID) ?? MailAccount()),
                            showAccountDot: model.selection.isUnified,
                            compact: preferences.compactList
                        ) {
                            model.open(message)
                        }

                        if index < model.visibleMessages.count - 1 {
                            Rectangle()
                                .fill(Theme.hairline)
                                .frame(height: 1)
                                .padding(.leading, 30)
                        }
                    }
                }
            }
            .scrollIndicators(.automatic)
            .pullToRefresh(isRefreshing: model.isRefreshing) {
                await model.refresh()
            }
        }
    }

    private var emptySymbol: String {
        switch model.listFilter {
        case .all: return model.isRefreshing ? "refresh-cw" : "inbox"
        case .unread: return "circle-check"
        case .flagged: return "star"
        }
    }

    private var emptyTitle: String {
        switch model.listFilter {
        case .all: return model.isRefreshing ? "Syncing…" : "No messages here"
        case .unread: return "All caught up"
        case .flagged: return "No starred messages"
        }
    }
}

private struct FilterSegment: View {
    var title: String
    var symbol: String
    var count: Int
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                LucideIcon(
                    name: symbol,
                    size: 10.5,
                    color: isSelected ? Theme.text : Theme.tertiary
                )
                Text(title)
                    .font(Theme.ui(11.5, isSelected ? .semibold : .medium))
                if count > 0 {
                    Text("\(count)")
                        .font(Theme.mono(10))
                        .opacity(0.55)
                }
            }
            .foregroundStyle(Theme.ink(isSelected ? 0.92 : 0.55))
            .frame(maxWidth: .infinity)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Theme.ink(isSelected ? 0.08 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.12), value: isSelected)
    }
}

struct MessageRow: View {
    @EnvironmentObject private var model: MailModel

    var message: MailMessage
    var isSelected: Bool
    var accent: Color
    var showAccountDot: Bool
    var compact: Bool
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 0) {
                Circle()
                    .fill(message.isUnread ? Theme.warm : Color.clear)
                    .frame(width: 7, height: 7)
                    .padding(.top, 5)
                    .padding(.trailing, 9)

                VStack(alignment: .leading, spacing: compact ? 2 : 3) {
                    HStack(spacing: 6) {
                        if showAccountDot {
                            Circle()
                                .fill(accent.opacity(0.85))
                                .frame(width: 6, height: 6)
                        }
                        Text(message.from.display)
                            .font(Theme.ui(13, message.isUnread ? .semibold : .medium))
                            .foregroundStyle(Theme.ink(message.isUnread ? 0.94 : 0.74))
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        if message.isFlagged {
                            LucideIcon(name: "star", size: 10, color: Theme.warm, filled: true)
                        }
                        Text(TimeLabel.compact(message.date))
                            .font(Theme.mono(11))
                            .foregroundStyle(Theme.ink(message.isUnread ? 0.55 : 0.38))
                    }

                    Text(message.subject)
                        .font(Theme.ui(12.5, message.isUnread ? .medium : .regular))
                        .foregroundStyle(Theme.ink(message.isUnread ? 0.88 : 0.62))
                        .lineLimit(1)

                    if !message.snippet.isEmpty && !compact {
                        Text(message.snippet)
                            .font(Theme.ui(11.5))
                            .foregroundStyle(Theme.ink(0.40))
                            .lineLimit(2)
                            .lineSpacing(1.5)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, compact ? 7 : 10)
            .background(rowBackground)
            .overlay(alignment: .leading) {
                if isSelected {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(Theme.warm)
                        .frame(width: 2.5)
                        .padding(.vertical, 7)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .contextMenu {
            Button(message.isFlagged ? "Remove star" : "Star") {
                model.toggleStar(message)
            }
            Button("Mark as unread") {
                model.markUnread(message)
            }
            if model.canArchive(message) {
                Button("Archive") {
                    model.archive(message)
                }
            }
            Divider()
            Button(model.isInTrash(message) ? "Delete permanently" : "Move to Trash", role: .destructive) {
                model.requestDelete(message)
            }
        }
    }

    private var rowBackground: some View {
        Rectangle()
            .fill(
                isSelected
                    ? Theme.warm.opacity(0.10)
                    : Theme.ink(hovering ? 0.035 : 0)
            )
    }
}
