#if os(macOS)
import AppKit

/// Transcript surfaces of the chosen theme and the syntax palette, all backed by `Assets.xcassets`
/// so they adapt to Light and Dark by themselves.
nonisolated enum TranscriptColors {

    static func accent(_ theme: CoCoTheme) -> NSColor {
        NSColor(named: theme.accentColorName) ?? .controlAccentColor
    }

    static func userBubble(_ theme: CoCoTheme) -> NSColor {
        NSColor(named: theme.bubbleColorName) ?? .quaternaryLabelColor
    }

    static func codeSurface(_ theme: CoCoTheme) -> NSColor {
        NSColor(named: theme.surfaceColorName) ?? .textBackgroundColor
    }

    static func syntax(_ kind: CodeToken.Kind) -> NSColor {
        let assetName: String = switch kind {
        case .comment: "SyntaxComment"
        case .string:  "SyntaxString"
        case .number:  "SyntaxNumber"
        case .keyword: "SyntaxKeyword"
        case .type:    "SyntaxType"
        }
        return NSColor(named: assetName) ?? .labelColor
    }

    /// Made on each use: a colour given an alpha keeps the appearance it was made in.
    static var quoteSurface: NSColor { .labelColor.withAlphaComponent(0.06) }

    static func quoteBar(
        quotesPerson: Bool,
        theme       : CoCoTheme
    ) -> NSColor {
        quotesPerson ? accent(theme) : .secondaryLabelColor
    }
}
#endif
