#if os(macOS)
import SwiftUI

/// The tones of what is set into a card. Each is a veil and no colour of its own, so it keeps the hue of the theme: a
/// panel is a step above its card, and a well is a step apart from its panel.
nonisolated enum ProviderSurface {

    /// Of the colour of what a panel has to say, over its own tone.
    static let tint = 0.06
    /// Of the line around a panel, and around one with something to say.
    static let hairline     = 0.06
    static let tintHairline = 0.26

    /// How far a well in a panel, with the colour of the panel, is from the ground at most.
    private static let lift = 0.12

    /// `color` for small words on any of these. `tint` is how much of the colour itself is laid under them.
    static func word(
        _ color       : Color,
        in colorScheme: ColorScheme,
        on theme      : CoCoTheme,
        tint          : Double = 0
    ) -> Color {
        color.legible(in: colorScheme, on: theme, tint: tint, glass: lift)
    }

    /// Over the surface of a card.
    static func panel(in colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .white.opacity(0.035) : .white.opacity(0.55)
    }

    /// Over a panel, for what is read as code.
    static func well(in colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .white.opacity(0.04) : .black.opacity(0.035)
    }
}
#endif
