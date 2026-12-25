#if os(macOS)
import AppKit

/// A small picture before words of a row, in their colour.
nonisolated enum RowIcon: Sendable, Hashable {

    case symbol(String)
    case logo(ModelProvider)

    private var source: NSImage? {
        switch self {
        case .symbol(let name):
            NSImage(systemSymbolName: name, accessibilityDescription: nil)
        case .logo(let provider):
            provider.assetName.flatMap(NSImage.init(named:)) ?? NSImage(systemSymbolName: provider.symbolName, accessibilityDescription: nil)
        }
    }

    /// The icon in a square of `side`, with `trailing` room after it.
    func image(
        side    : CGFloat,
        trailing: CGFloat,
        color   : NSColor
    ) -> NSImage {
        let source = source
        let image  = NSImage(size: CGSize(width: side + trailing, height: side), flipped: false) { frame in
            guard let source, let context = NSGraphicsContext.current?.cgContext else { return true }

            let scale = side / max(source.size.width, source.size.height, 1)
            let size  = CGSize(width: source.size.width * scale, height: source.size.height * scale)
            // Only the shape is taken from it: the colour lets some through, which must be the ground and not the icon.
            context.beginTransparencyLayer(in: frame, auxiliaryInfo: nil)
            source.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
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
