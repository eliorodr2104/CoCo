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
        (source ?? NSImage()).tinted(color, side: side, trailing: trailing)
    }
}
#endif
