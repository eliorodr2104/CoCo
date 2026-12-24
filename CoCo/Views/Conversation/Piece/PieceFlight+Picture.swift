#if os(macOS)
import AppKit

extension PieceFlight.Load {

    /// `piece` with a picture of `area` of `view` as it is drawn now, on `ground`: words alone would be lost over the
    /// chat they fly over.
    @MainActor
    init?(
        _ piece     : MessageQuote,
        showing area: CGRect,
        of view     : NSView,
        on ground   : NSColor,
        radius      : CGFloat
    ) {
        guard area.width > 1, area.height > 1, let place = view.globalFrame(of: area),
              let drawn = view.bitmapImageRepForCachingDisplay(in: area) else { return nil }

        view.cacheDisplay(in: area, to: drawn)
        guard let image = drawn.cgImage,
              let context = QuoteLiftRenderer.context(width: image.width, height: image.height) else { return nil }

        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            context.setFillColor(ground.cgColor)
        }
        context.fill(whole)
        context.draw(image, in: whole)
        guard let picture = context.makeImage() else { return nil }

        self.init(quote: piece, image: picture, source: place, radius: radius)
    }
}
#endif
