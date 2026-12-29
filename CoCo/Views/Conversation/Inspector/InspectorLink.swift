#if os(macOS)
import AppKit
import Observation

/// What the column of `Details` and their part of the window's toolbar tell each other. They are in two trees of views, so
/// neither can hand it down to the other.
@Observable
final class InspectorLink {

    /// How wide the column is. It is another width at each step of a resize, and only what asks for it hears of it.
    var width: CGFloat = ChatInspector.width

    /// The same once its edge is let go: the window goes no narrower than both sides of it need.
    var restingWidth: CGFloat = ChatInspector.width

    /// Where the tab of the changes ends, from the column's edge and from the top of the window.
    var root: CGPoint?

    /// The terminal that is about to be ended, once the person says so.
    var leaving: UUID?

    /// Opens and closes the column at once, before SwiftUI puts anything in it: what comes with the keyboard would lose it
    /// in a column that is not in the window yet. Not observed: the window would be built again at each opening.
    @ObservationIgnored
    var isOpen = false {
        didSet { split?.show(isOpen, isAnimated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) }
    }

    /// What has the column in it.
    @ObservationIgnored
    weak var split: DetailsSplitController?
}
#endif
