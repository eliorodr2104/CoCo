#if os(macOS)
import AppKit

extension NSView {

    /// Where `area` of the view is in SwiftUI's global space, which grows down from the top of the window. Nil out of
    /// a window.
    func globalFrame(of area: CGRect) -> CGRect? {
        guard let window else { return nil }

        let inWindow = convert(area, to: nil)
        return CGRect(
            x     : inWindow.minX,
            y     : window.frame.height - inWindow.maxY,
            width : inWindow.width,
            height: inWindow.height
        )
    }

    /// How far down the window's toolbar comes over its content.
    var toolbarHeight: CGFloat {
        guard let window, let height = window.contentView?.bounds.height else { return 0 }

        return max(height - window.contentLayoutRect.maxY, 0)
    }
}
#endif
