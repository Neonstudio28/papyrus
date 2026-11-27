import Foundation

/// Decides when a downward overscroll becomes a refresh.
///
/// Scroll views rubber-band past their top edge, so a negative content offset
/// is the pull. The rule lives here, apart from the view, so it can be
/// exercised without SwiftUI.
enum PullRefresh {
    /// How far past the top the list must be pulled before mail is fetched.
    static let threshold: CGFloat = 64

    /// Moving above this offset means the pull ended and can start again.
    static let restOffset: CGFloat = -8

    static func shouldStart(offset: CGFloat, isRefreshing: Bool, armed: Bool) -> Bool {
        offset < -threshold && !armed && !isRefreshing
    }

    static func shouldRearm(offset: CGFloat) -> Bool {
        offset > restOffset
    }

    /// 0 at rest, 1 once the pull is far enough to refresh.
    static func progress(offset: CGFloat) -> CGFloat {
        guard offset < 0 else { return 0 }
        return min(1, max(0, -offset / threshold))
    }
}
