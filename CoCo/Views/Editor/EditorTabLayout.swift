#if os(macOS)
import CoreGraphics

/// How wide each tab is: all of them fill the bar evenly, until that would leave too little of a name to read. From there
/// on they stay as wide as they are, and scroll.
nonisolated struct EditorTabLayout: Equatable, Sendable {

    /// Leaves room for a short name as `index.html`, beside the icon and the ×.
    static let minimumTabWidth: CGFloat = 132
    static let spacing        : CGFloat = 4

    let tabWidth   : CGFloat
    let isScrolling: Bool

    /// `width` is what there is for the tabs and for what is between them.
    init(count: Int, width: CGFloat) {
        let count = CGFloat(max(count, 1))
        let share = (width - Self.spacing * (count - 1)) / count
        tabWidth    = max(share, Self.minimumTabWidth)
        isScrolling = share < Self.minimumTabWidth
    }
}
#endif
