#if os(macOS)
import AppKit

/// What a row's symbol is drawn from. The appearance is part of it: a colour that follows the theme is the same
/// colour in light and dark, but its picture is not.
nonisolated struct SymbolImageKey: Hashable {

    let name      : String
    let size      : CGFloat
    let weight    : NSFont.Weight
    let color     : NSColor
    let appearance: NSAppearance.Name
}
#endif
