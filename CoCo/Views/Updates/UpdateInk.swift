import SwiftUI

/// The two colours of an update: the theme's accent, and amber while its signature is not known to be good.
nonisolated enum UpdateInk {

    /// How much of the colour itself may be under it.
    private static let tint = 0.2

    static func accent(in colorScheme: ColorScheme, on theme: CoCoTheme) -> Color {
        Color(theme.accentColorName).legible(in: colorScheme, on: theme, tint: tint)
    }

    /// For signs and lines. On a light ground it is as dark as those have to be, and no more: any darker it is brown.
    static func amber(in colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color(red: 1, green: 0.78, blue: 0.2) : Color(red: 0.7, green: 0.435, blue: 0)
    }

    static func amberWords(in colorScheme: ColorScheme, on theme: CoCoTheme) -> Color {
        amber(in: colorScheme).legible(in: colorScheme, on: theme, tint: tint)
    }
}
