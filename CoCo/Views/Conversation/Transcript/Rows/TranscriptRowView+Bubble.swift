#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Bubble

    /// A person's message uses the theme's flat bubble surface with no tail or gradient; an assistant
    /// fallback bubble uses a quiet veil with a hairline edge.
    func drawBubble(
        _ row: PreparedRow,
        geometry: RowGeometry,
        isPerson: Bool
    ) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        let surface = geometry.surface
        let path = BubblePath.path(
            surface: surface,
            tightTrailing: isPerson
        )
        context.saveGState()
        context.addPath(path)
        context.clip()
        if isPerson {
            context.setFillColor(TranscriptColors.userBubble(style.theme).cgColor)
            context.fill(surface)
        } else {
            context.setFillColor(NSColor.labelColor.withAlphaComponent(0.04).cgColor)
            context.fill(surface)
        }
        if isBubbleSelected {
            context.setFillColor(NSColor.labelColor.withAlphaComponent(0.10).cgColor)
            context.fill(surface)
        } else if flashAmount > 0 {
            context.setFillColor((isPerson ? NSColor.labelColor : TranscriptColors.accent(style.theme))
                .withAlphaComponent(0.24 * flashAmount).cgColor)
            context.fill(surface)
        }
        if !isPerson {
            context.addPath(path)
            context.setStrokeColor(NSColor.labelColor.withAlphaComponent(0.07).cgColor)
            context.setLineWidth(2)
            context.strokePath()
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
