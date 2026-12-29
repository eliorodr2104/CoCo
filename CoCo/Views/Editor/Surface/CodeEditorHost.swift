#if os(macOS)
import AppKit

/// A place for an editor on screen. The editor is taken out of the place it had before, with all it has.
final class CodeEditorHost: NSView {

    /// The key of Esc.
    static let escape: UInt16 = 53

    let surface: CodeEditorSurface

    /// What Esc does in a text that is only to be looked at.
    var onEscape: (() -> Void)?

    init(_ surface: CodeEditorSurface) {
        self.surface = surface
        super.init(frame: .zero)
        clipsToBounds = true
        surface.view.translatesAutoresizingMaskIntoConstraints = true
        surface.view.autoresizingMask = [.width, .height]
        surface.view.frame = bounds
        addSubview(surface.view)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // It may be in another place already.
        if window != nil { surface.arrive() } else if surface.view.superview === self { surface.leave() }
    }

    override func layout() {
        super.layout()
        guard window != nil, bounds.height > 0 else { return }

        surface.settle()
    }

    override func viewWillStartLiveResize() {
        super.viewWillStartLiveResize()
        surface.isPulled = true
    }

    /// What is only made roughly while an edge is pulled is made as it is to be, in the layout that comes before anything is
    /// drawn again. Not here: AppKit says this to a view that is taken out as well, in the middle of SwiftUI's own layout.
    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        surface.isPulled = false
        needsLayout      = true
    }

    /// Only keys the text has no use for come this far.
    override func keyDown(with event: NSEvent) {
        if event.keyCode == Self.escape, let onEscape {
            onEscape()
        } else {
            super.keyDown(with: event)
        }
    }
}
#endif
