#if os(macOS)
import AppKit
import SwiftUI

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

    /// An error's title. The system's red is too light for words on a light theme.
    static let alert = NSColor(name: nil) { appearance in
        appearance.isDark ? .systemRed : .systemRed.blended(withFraction: 0.25, of: .black) ?? .systemRed
    }

    /// Lines a change added, dark enough for words on a light theme.
    static let added = NSColor(name: nil) { appearance in
        appearance.isDark ? .systemGreen : .systemGreen.blended(withFraction: 0.45, of: .black) ?? .systemGreen
    }

    /// The ground of a tool line that failed.
    static var failureSurface: NSColor { alert.withAlphaComponent(0.09) }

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

    /// Of code in the person's bubble: lighter or darker than elsewhere, as far as it takes to be read there.
    static func quotedSyntax(_ kind: CodeToken.Kind, in theme: CoCoTheme) -> NSColor {
        quotedSyntax[theme]?[kind] ?? syntax(kind)
    }

    private static let quotedSyntax = Dictionary(uniqueKeysWithValues: CoCoTheme.allCases.map { theme in
        (theme, Dictionary(uniqueKeysWithValues: CodeToken.Kind.allCases.map { ($0, onBubble(syntax($0), in: theme)) }))
    })

    /// All through AppKit. Rows are prepared off the main thread, and there SwiftUI can wait for ever to resolve a colour.
    static func onBubble(_ color: NSColor, in theme: CoCoTheme) -> NSColor {
        func shade(_ name: NSAppearance.Name, toward pole: NSColor) -> NSColor {
            var shade = pole
            NSAppearance(named: name)?.performAsCurrentDrawingAppearance {
                guard let bubble = userBubble(theme).resolved, let ground = quoteSurface.resolved?.over(bubble) else { return }

                shade = stride(from: 0, to: 1, by: 0.05).lazy
                    .compactMap { color.blended(withFraction: $0, of: pole)?.usingColorSpace(.sRGB) }
                    .first { ($0.resolved?.contrast(with: ground) ?? 0) >= Color.textContrast } ?? pole
            }
            return shade
        }
        let light = shade(.aqua, toward: .black)
        let dark  = shade(.darkAqua, toward: .white)
        return NSColor(name: nil) { $0.isDark ? dark : light }
    }

    /// A branch among the lanes of a history.
    static func lane(_ lane: Int, theme: CoCoTheme) -> NSColor {
        let others: [CodeToken.Kind] = [.string, .keyword, .number, .type]
        return lane == 0 ? accent(theme) : syntax(others[(lane - 1) % others.count])
    }

    /// From a branch's colour to another's in even steps, for the line that goes from the one to the other. They are
    /// mixed as the eye sees them, so that no step is grey.
    static func lanes(from start: Int, to end: Int, theme: CoCoTheme) -> [Color] {
        let first = Color(nsColor: lane(start, theme: theme))
        guard start != end else { return [first] }

        return blend(first, Color(nsColor: lane(end, theme: theme)), steps: 6)
    }

    static func blend(_ first: Color, _ last: Color, steps: Int) -> [Color] {
        (0 ... steps).map { first.mix(with: last, by: Double($0) / Double(steps), in: .perceptual) }
    }

    /// What a plan has behind it: an emerald with a little of the theme in it.
    static func done(_ theme: CoCoTheme) -> Color {
        Color(red: 0.16, green: 0.86, blue: 0.58).mix(with: Color(nsColor: accent(theme)), by: 0.12, in: .perceptual)
    }

    /// Made on each use: a colour given an alpha keeps the appearance it was made in.
    static var quoteSurface: NSColor { .labelColor.withAlphaComponent(0.06) }

    /// Quieter than what the person wrote, yet darker than the system's secondary label, which is too faint
    /// on a light bubble. It follows the appearance by itself, as laid out text keeps its colour.
    static let quoteText = NSColor(name: nil) { appearance in
        (appearance.isDark ? NSColor.white : .black).withAlphaComponent(0.65)
    }

    static var quoteDivider: NSColor { .labelColor.withAlphaComponent(0.1) }

    static func quoteBar(
        quotesPerson: Bool,
        theme       : CoCoTheme
    ) -> NSColor {
        quotesPerson ? accent(theme) : .secondaryLabelColor
    }
}
#endif
