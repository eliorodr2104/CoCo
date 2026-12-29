import SwiftUI

/// The colours of words in the sidebar. Its words are on more than the theme's plain grounds: a row that is open has a
/// fill, and the filters have a glass of their own.
nonisolated enum SidebarInk {

    /// How much of the text's colour is laid under an open row.
    static let selectedFill = 0.10

    /// Second-rank words. The system's secondary is under 4.5:1 on some of these grounds.
    static let quiet = Color.primary.opacity(0.74)

    /// Third-rank words: chat status/time caption and what is said under the name of a project.
    static let subtitle = Color.primary.opacity(0.68)

    /// `color` for the words of a row, open or not.
    static func row(
        _ color       : Color,
        in colorScheme: ColorScheme,
        on theme      : CoCoTheme
    ) -> Color {
        color.legible(in: colorScheme, on: theme).mix(with: colorScheme == .dark ? .white : .black, by: 0.2)
    }

    /// `color` on the filters' glass, which is lighter than any ground of the theme when it is dark, and has the grey of
    /// the boxes on it when it is not.
    static func glass(
        _ color       : Color,
        in colorScheme: ColorScheme,
        on theme      : CoCoTheme
    ) -> Color {
        let isDark = colorScheme == .dark
        return color.legible(in: colorScheme, on: theme).mix(with: isDark ? .white : .black, by: isDark ? 0.36 : 0.12)
    }
}
