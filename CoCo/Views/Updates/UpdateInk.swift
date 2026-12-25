#if os(macOS)
import AppKit
#endif
import SwiftUI

/// The two colours of an update: the theme's accent, and amber while its signature is not known to be good.
nonisolated enum UpdateInk {

    /// How much of the colour itself may be under it.
    private static let tint = 0.2

    /// The light around a thin line, in place of a blur: how far beyond it each layer goes, and how strong it is. They lie
    /// one over the other, and fade out together.
    static let glow: [(spread: CGFloat, strength: Double)] = [(8.75, 0.03), (6.5, 0.05), (4.5, 0.07), (2.75, 0.09), (1.25, 0.12)]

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

    #if os(macOS)
    /// The hue a line of light turns to along its way: violet goes to indigo, and amber to orange.
    static func neighbour(of color: Color, in colorScheme: ColorScheme) -> Color {
        var environment = EnvironmentValues()
        environment.colorScheme = colorScheme
        guard let base = NSColor(cgColor: color.resolve(in: environment).cgColor)?.usingColorSpace(.sRGB) else { return color }

        return Color(
            hue       : (base.hueComponent + 0.96).truncatingRemainder(dividingBy: 1),
            saturation: base.saturationComponent,
            brightness: base.brightnessComponent
        )
    }
    #endif
}
