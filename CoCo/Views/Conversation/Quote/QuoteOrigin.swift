#if os(macOS)
import AppKit

/// Where a quote's card grows from: the lines of a selection in sight, or a quote's row above the composer.
///
/// Rectangles are in SwiftUI's global space: points down from the top-left of the window's frame.
struct QuoteOrigin {

    /// Words taken off the page.
    struct Extract {

        /// The selection as it is drawn without them, filling the origin's `bounds`.
        let rest  : NSImage
        /// Nothing but the words, clear around them, filling `frame`.
        let glyphs: CGImage
        let frame : CGRect
    }

    let lines  : [CGRect]
    /// The selection exactly as it is drawn, clear outside its lines, filling `bounds`.
    var picture: NSImage?
    /// The first words of the selection.
    var words  : [QuoteWord] = []
    /// Takes the words at these places in `words` off the page, which has them again once they are gone from
    /// over it.
    var extract: ([Int]) -> Extract? = { _ in nil }

    var bounds: CGRect {
        lines.reduce(.null) { $0.union($1) }
    }

    /// The same words, from a corner that is there in global space.
    func seen(from corner: CGPoint) -> QuoteOrigin {
        QuoteOrigin(
            lines  : lines.map { $0.offsetBy(dx: -corner.x, dy: -corner.y) },
            picture: picture,
            words  : words,
            extract: extract
        )
    }
}

extension QuoteOrigin {

    /// The words `view` shows, or that it lies under; nil when it is out of sight.
    @MainActor
    init?(words view: NSView, hasPicture: Bool = false) {
        guard !view.visibleRect.isEmpty, let frame = view.globalFrame(of: view.bounds) else { return nil }

        self.init(lines: [frame])
        guard hasPicture, let drawn = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }

        view.cacheDisplay(in: view.bounds, to: drawn)
        let picture = NSImage(size: view.bounds.size)
        picture.addRepresentation(drawn)
        self.picture = picture
    }
}
#endif
