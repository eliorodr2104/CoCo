#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Bubble

    /// A person's message, on the theme's flat bubble surface.
    func drawBubble(
        _ row: PreparedRow,
        geometry: RowGeometry
    ) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        let surface = geometry.surface
        let path = BubblePath.path(
            surface: surface,
            tightTrailing: true
        )
        context.saveGState()
        context.addPath(path)
        context.clip()
        context.setFillColor(TranscriptColors.userBubble(style.theme).cgColor)
        context.fill(surface)
        if isBubbleSelected {
            context.setFillColor(NSColor.labelColor.withAlphaComponent(0.10).cgColor)
            context.fill(surface)
        } else if flashAmount > 0 {
            context.setFillColor(NSColor.labelColor.withAlphaComponent(0.24 * flashAmount).cgColor)
            context.fill(surface)
        }
        context.restoreGState()
        drawQuotes(of: row, in: path)
        if isOutlined, !isBubbleSelected { strokeFocus(NSBezierPath(cgPath: path)) }
    }

    /// Draws borderless assistant replies without bubble chrome or box selection, keeping flash, focus and quotes.
    func drawDocument(
        _ row   : PreparedRow,
        geometry: RowGeometry
    ) {
        let surface = geometry.surface
        let path    = NSBezierPath(cgPath: BubblePath.outline(around: surface))
        if flashAmount > 0 {
            TranscriptColors.accent(style.theme).withAlphaComponent(0.18 * flashAmount).setFill()
            path.fill()
        }
        if isOutlined {
            strokeFocus(path)
        }
        drawQuotes(of: row, in: nil)
    }
}
#endif
