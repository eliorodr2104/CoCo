#if os(macOS)
import AppKit

/// The terminal's font, with the icons `lsd`, `eza` or `starship` write when the person has a Nerd Font for them.
///
/// SwiftTerm lets CoreText look for what a font lacks, and makes the bold and italic ones out of the font it is given.
/// The system's own monospaced font does not take part: it ignores the fonts it is told to look in for the icons, and
/// its bold forgets them. Menlo keeps to them in every style, so it is the one that is used with them.
nonisolated enum TerminalFontResolver {

    static let size = NSFont.systemFontSize

    /// Looked for once: a font installed later is there the next time the app starts.
    static let installed = font(families: CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? [])

    /// The system's monospaced font when none of `families` has the icons.
    static func font(families: [String]) -> NSFont {
        guard let icons = iconFamily(in: families),
              let base  = NSFont(name: "Menlo-Regular", size: size)
        else {
            return .monospacedSystemFont(ofSize: size, weight: .regular)
        }
        let fallbacks = [icons, "Apple Symbols", "Apple Color Emoji"].map { NSFontDescriptor(fontAttributes: [.family: $0]) }
        return NSFont(descriptor: base.fontDescriptor.addingAttributes([.cascadeList: fallbacks]), size: size) ?? base
    }

    /// The Nerd Font whose icons fit a terminal best: `Mono` ones are as wide as a letter, `Propo` ones as they like.
    static func iconFamily(in families: [String]) -> String? {
        func rank(_ family: String) -> Int {
            switch family {
            case "Symbols Nerd Font Mono":                       0
            case "JetBrainsMono Nerd Font Mono":                 1
            case let name where name.hasSuffix("Nerd Font Mono"): 2
            case let name where name.hasSuffix("Nerd Font"):      3
            default:                                             4
            }
        }
        return families
            .filter { $0.contains("Nerd Font") }
            .min { (rank($0), $0) < (rank($1), $1) }
    }
}
#endif
