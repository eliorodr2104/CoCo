import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Settings ink")
struct SettingsInkTests {

    private nonisolated static let schemes: [ColorScheme] = [.light, .dark]

    @Test("Every word can be read on the ground, on a card and on a chosen row", arguments: CoCoTheme.allCases, schemes)
    func words(theme: CoCoTheme, scheme: ColorScheme) {
        let words: [(String, Color)] = [
            ("accent", Color(theme.accentColorName)), ("red", .red), ("orange", .orange), ("green", .green),
        ]
        for name in [theme.groundColorName, theme.surfaceColorName] {
            let plain    = rgb(Color(name), in: scheme)
            let selected = blend(.primary.opacity(SettingsInk.selected), over: plain, in: scheme)
            for (place, ground) in [("plain", plain), ("selected", selected)] {
                for (word, color) in [("primary", Color.primary), ("quiet", SettingsInk.quiet)]
                    + words.map({ ($0, SettingsInk.word($1, in: scheme, on: theme)) }) {
                    let ratio = contrast(blend(color, over: ground, in: scheme), ground)
                    #expect(ratio >= 4.5, "\(theme.title) \(scheme) \(word) on \(place) \(name): \(ratio)")
                }
            }
        }
    }

    @Test("Both parts of a segmented control can be read, on a card and on the ground of a sheet", arguments: CoCoTheme.allCases, schemes)
    func segmented(theme: CoCoTheme, scheme: ColorScheme) {
        for name in [theme.groundColorName, theme.surfaceColorName] {
            let track = blend(.primary.opacity(SettingsInk.track), over: rgb(Color(name), in: scheme), in: scheme)
            let thumb = blend(SettingsInk.thumb(in: scheme), over: track, in: scheme)
            for (place, color, ground) in [("other", SettingsInk.quiet, track), ("chosen", Color.primary, thumb)] {
                let ratio = contrast(blend(color, over: ground, in: scheme), ground)
                #expect(ratio >= 4.5, "\(theme.title) \(scheme) \(place) on \(name): \(ratio)")
            }
        }
    }

    // Measured here on its own, and not with what the app measures with.

    private func resolved(_ color: Color, in scheme: ColorScheme) -> Color.Resolved {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        return color.resolve(in: environment)
    }

    private func rgb(_ color: Color, in scheme: ColorScheme) -> [Double] {
        let color = resolved(color, in: scheme)
        return [color.red, color.green, color.blue].map(Double.init)
    }

    private func blend(_ color: Color, over ground: [Double], in scheme: ColorScheme) -> [Double] {
        let opacity = Double(resolved(color, in: scheme).opacity)
        return zip(rgb(color, in: scheme), ground).map { $0 * opacity + $1 * (1 - opacity) }
    }

    private func contrast(_ one: [Double], _ two: [Double]) -> Double {
        let lights = [one, two].map { color in
            let linear = color.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2] + 0.05
        }
        return max(lights[0], lights[1]) / min(lights[0], lights[1])
    }
}
