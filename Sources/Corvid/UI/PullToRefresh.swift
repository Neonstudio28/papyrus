import SwiftUI

/// Pull down past the top of a scroll view to fetch mail.
///
/// Applied to the message list and the mailbox rail, so refreshing works
/// wherever there is a list — including an empty inbox, which is where it is
/// needed most.
struct PullToRefreshModifier: ViewModifier {
    var isRefreshing: Bool
    var action: () async -> Void

    @State private var offset: CGFloat = 0
    @State private var armed = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { _, newValue in
                offset = newValue
                if PullRefresh.shouldRearm(offset: newValue) {
                    armed = false
                } else if PullRefresh.shouldStart(offset: newValue, isRefreshing: isRefreshing, armed: armed) {
                    armed = true
                    Task { await action() }
                }
            }
            .overlay(alignment: .top) {
                indicator
            }
    }

    private var progress: CGFloat { PullRefresh.progress(offset: offset) }

    @ViewBuilder
    private var indicator: some View {
        if isRefreshing || progress > 0.02 {
            HStack(spacing: 6) {
                if isRefreshing {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    LucideIcon(name: "refresh-cw", size: 10, color: Theme.secondary)
                        .rotationEffect(.degrees(Double(progress) * 180))
                }

                Text(label)
                    .font(Theme.ui(10.5, .medium))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(
                Capsule().fill(Theme.list)
            )
            .overlay(
                Capsule().strokeBorder(Theme.hairline, lineWidth: 0.8)
            )
            .padding(.top, 6)
            .opacity(isRefreshing ? 1 : Double(progress))
            .allowsHitTesting(false)
            .animation(.easeOut(duration: 0.12), value: isRefreshing)
        }
    }

    private var label: String {
        if isRefreshing { return "Checking for mail" }
        return progress >= 1 ? "Release to refresh" : "Pull to refresh"
    }
}

extension View {
    func pullToRefresh(isRefreshing: Bool, action: @escaping () async -> Void) -> some View {
        modifier(PullToRefreshModifier(isRefreshing: isRefreshing, action: action))
    }
}
