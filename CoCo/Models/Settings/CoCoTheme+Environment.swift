import SwiftUI

extension EnvironmentValues {

    @Entry var cocoTheme: CoCoTheme = .graphite
}

extension CoCoTheme {

    /// Readable on a fill of the theme's accent. Dark appearances have light accents, which white is
    /// too faint on; an inactive window turns the fill gray, and the label goes with it.
    func accentLabelColor(
        in colorScheme: ColorScheme,
        isActive      : Bool
    ) -> Color {
        guard isActive else { return .primary }

        return colorScheme == .dark ? Color(groundColorName) : .white
    }
}
