#if os(macOS)
import AppKit

nonisolated extension NSImage {

    /// The shape of it in one color, in a square of `side`, with `trailing` room after it.
    func tinted(
        _ color : NSColor,
        side    : CGFloat,
        trailing: CGFloat = 0
    ) -> NSImage {
        let image = NSImage(size: CGSize(width: side + trailing, height: side), flipped: false) { [self] frame in
            guard let context = NSGraphicsContext.current?.cgContext else { return true }

            let scale  = side / max(size.width, size.height, 1)
            let fitted = CGSize(width: size.width * scale, height: size.height * scale)
            // Only the shape is taken from it: the colour lets some through, which must be the ground and not the icon.
            context.beginTransparencyLayer(in: frame, auxiliaryInfo: nil)
            draw(in: CGRect(x: (side - fitted.width) / 2, y: (side - fitted.height) / 2, width: fitted.width, height: fitted.height))
            color.setFill()
            frame.fill(using: .sourceIn)
            context.endTransparencyLayer()
            return true
        }
        // Its colour follows the appearance, so it is drawn anew each time.
        image.cacheMode = .never
        return image
    }
}
#endif
