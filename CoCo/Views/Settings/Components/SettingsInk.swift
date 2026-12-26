import SwiftUI

/// The colours of Settings, over the grounds of the theme.
nonisolated enum SettingsInk {

    /// Second-rank words. The system's secondary is under 4.5:1 on some of the themes' grounds.
    static let quiet = SidebarInk.quiet

    // How much of the text's colour is laid on a ground.
    static let hairline = 0.08
    static let field    = 0.05
    static let selected = 0.05
    static let track    = 0.06
    static let hover    = 0.08

    /// Under the chosen part of a `SettingsSegmented`.
    static func thumb(in colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .white.opacity(0.16) : .white
    }

    /// `color` for words, on a card, on the ground, or on a chosen row.
    static func word(
        _ color       : Color,
        in colorScheme: ColorScheme,
        on theme      : CoCoTheme
    ) -> Color {
        SidebarInk.row(color, in: colorScheme, on: theme)
    }
}
