#if os(macOS)
import AppKit

/// The divider beside `Details`: a line as thin as the screen has them, in the colour of the one beside the sidebar.
final class DetailsSplitView: NSSplitView {

    /// Hears that a divider or the window's edge was let go.
    var onRest: () -> Void = {}

    /// Whether the divider is held.
    private(set) var isPulled = false

    override var dividerThickness: CGFloat { 1 / (window?.backingScaleFactor ?? 2) }
    override var dividerColor: NSColor { .separatorColor }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        onRest()
    }

    /// Comes back once the divider is let go. Nobody can move the window meanwhile, and AppKit does not look for where it
    /// could be moved by at each step.
    override func mouseDown(with event: NSEvent) {
        let isMovable = window?.isMovable ?? true
        window?.isMovable = false
        isPulled = true
        super.mouseDown(with: event)
        isPulled = false
        window?.isMovable = isMovable
    }
}
#endif
