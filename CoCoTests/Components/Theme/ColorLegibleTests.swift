import SwiftUI
import Testing
@testable import CoCo

@Suite("Legible colours")
struct ColorLegibleTests {

    private nonisolated static let schemes: [ColorScheme] = [.light, .dark]

    /// The words that take a colour: the accent, and what a chat says of itself.
    private static func inks(of theme: CoCoTheme) -> [(name: String, color: Color)] {
        [
            ("accent", Color(theme.accentColorName)),
            ("orange", .orange),
            ("green", .green),
            ("red", .red),
        ]
    }

    @Test("Every coloured word reaches 4.5:1 on its theme's grounds, in its own hue", arguments: CoCoTheme.allCases, schemes)
    func contrast(theme: CoCoTheme, scheme: ColorScheme) throws {
        for (name, color) in Self.inks(of: theme) {
            let ink = rgb(color.legible(in: scheme, on: theme), in: scheme)
            for ground in [theme.surfaceColorName, theme.groundColorName] {
                let ratio = contrast(ink, rgb(Color(ground), in: scheme))
                #expect(ratio >= 4.5, "\(theme.title) \(scheme) \(name) on \(ground): \(ratio)")
            }
            let before = try #require(hue(of: rgb(color, in: scheme)))
            let after  = try #require(hue(of: ink), "\(theme.title) \(scheme) \(name) lost its colour")
            let turn   = abs(before - after)
            #expect(min(turn, 360 - turn) < 20, "\(theme.title) \(scheme) \(name): \(before)° became \(after)°")
        }
    }

    @Test("A pill's words are read on the tint under them", arguments: CoCoTheme.allCases, schemes)
    func pills(theme: CoCoTheme, scheme: ColorScheme) {
        for (name, color) in Self.inks(of: theme) {
            let ink  = rgb(color.legible(in: scheme, on: theme, tint: 0.14), in: scheme)
            let fill = rgb(color, in: scheme)
            let base = rgb(Color(theme.surfaceColorName), in: scheme)
            let pill = zip(fill, base).map { $0 * 0.14 + $1 * 0.86 }
            #expect(contrast(ink, pill) >= 4.5, "\(theme.title) \(scheme) \(name)")
        }
    }

    @Test("Themes that were too faint were so, and a colour that is read already is left alone")
    func changesOnlyWhatItMust() {
        for (theme, scheme) in [(CoCoTheme.solarized, ColorScheme.dark), (.monokai, .dark), (.nord, .light)] {
            let raw = rgb(Color(theme.accentColorName), in: scheme)
            #expect(contrast(raw, rgb(Color(theme.surfaceColorName), in: scheme)) < 4)
        }
        let accent = Color(CoCoTheme.graphite.accentColorName)
        #expect(accent.legible(in: .dark, on: .graphite) == accent)
        #expect(accent.legible(in: .light, on: .graphite) == accent)
    }

    // Measured here on its own, and not with what the app measures with.

    private func rgb(_ color: Color, in scheme: ColorScheme) -> [Double] {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let resolved = color.resolve(in: environment)
        return [resolved.red, resolved.green, resolved.blue].map(Double.init)
    }

    private func contrast(_ one: [Double], _ two: [Double]) -> Double {
        let lights = [one, two].map { color in
            let linear = color.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2] + 0.05
        }
        return max(lights[0], lights[1]) / min(lights[0], lights[1])
    }

    /// Nil for a gray.
    private func hue(of color: [Double]) -> Double? {
        let (red, green, blue) = (color[0], color[1], color[2])
        let top    = max(red, green, blue)
        let spread = top - min(red, green, blue)
        guard spread > 0.08 else { return nil }

        let sixth = switch top {
            case red  : (green - blue) / spread
            case green: (blue - red) / spread + 2
            default   : (red - green) / spread + 4
        }
        return (sixth * 60 + 360).truncatingRemainder(dividingBy: 360)
    }
}
