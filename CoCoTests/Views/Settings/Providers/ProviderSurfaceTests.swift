#if os(macOS)
import SwiftUI
import Testing
@testable import CoCo

@Suite("Provider surfaces")
struct ProviderSurfaceTests {

    private nonisolated static let schemes: [ColorScheme] = [.light, .dark]
    private nonisolated static let tints  : [(String, Color?)] = [("plain", nil), ("green", .green), ("orange", .orange), ("red", .red)]

    /// Everything words are laid on: a panel of each colour, and the well in it.
    private func grounds(
        _ theme      : CoCoTheme,
        _ environment: EnvironmentValues
    ) -> [(name: String, panel: Color.Resolved, well: Color.Resolved)] {
        let scheme = environment.colorScheme
        let card   = Color(theme.surfaceColorName).resolve(in: environment)
        let plain  = ProviderSurface.panel(in: scheme).resolve(in: environment).over(card)
        return (Self.tints + [("accent", Color(theme.accentColorName))]).map { name, tint in
            let panel = tint?.resolve(in: environment).over(plain, opacity: ProviderSurface.tint) ?? plain
            return (name, panel, ProviderSurface.well(in: scheme).resolve(in: environment).over(panel))
        }
    }

    private func environment(_ scheme: ColorScheme) -> EnvironmentValues {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        return environment
    }

    @Test("Every word and every colour of code can be read on a panel and in its well", arguments: CoCoTheme.allCases, schemes)
    func words(theme: CoCoTheme, scheme: ColorScheme) {
        let environment = environment(scheme)
        let plain = [("primary", Color.primary), ("quiet", SettingsInk.quiet)]
        let words = plain + [
            ("accent", Color(theme.accentColorName)), ("red", .red), ("orange", .orange), ("green", .green),
        ].map { ($0, SettingsInk.word($1, in: scheme, on: theme)) }
        let code = plain + [ProviderCommandLine.Token.Kind.folder, .executable, .flag, .value, .quoted, .mark]
            .map { ("\($0)", ProviderCommandLine.color(of: $0, in: scheme, on: theme)) }
        for (tint, panel, well) in grounds(theme, environment) {
            for (place, ground, inks) in [("panel", panel, words), ("well", well, code)] {
                for (word, color) in inks {
                    let ratio = color.resolve(in: environment).over(ground).contrast(with: ground)
                    #expect(ratio >= Color.textContrast, "\(theme.title) \(scheme) \(word) on \(tint) \(place): \(ratio)")
                }
            }
            for color in [Color.green, .orange, .secondary] {
                let ink    = ProviderSurface.word(color, in: scheme, on: theme, tint: ProviderPanelPill.tint)
                let ground = ink.resolve(in: environment).over(panel, opacity: ProviderPanelPill.tint)
                // The pill looks for a readable colour by itself, and has to be content with this one.
                let ratio  = ink.legible(in: scheme, on: theme, tint: ProviderPanelPill.tint)
                    .resolve(in: environment).over(ground).contrast(with: ground)
                #expect(ratio >= Color.textContrast, "\(theme.title) \(scheme) \(color) pill on \(tint) panel: \(ratio)")
            }
        }
    }

    @Test("A colour worked out again is the same one, so words at rest are not drawn again", arguments: schemes)
    func rest(scheme: ColorScheme) {
        for theme in CoCoTheme.allCases {
            #expect(SettingsInk.word(.red, in: scheme, on: theme) == SettingsInk.word(.red, in: scheme, on: theme))
        }
    }

    @Test("A panel is a step above its card and never a hole in it, and a well a step from its panel", arguments: CoCoTheme.allCases, schemes)
    func steps(theme: CoCoTheme, scheme: ColorScheme) {
        let environment = environment(scheme)
        let card        = Color(theme.surfaceColorName).resolve(in: environment)
        let (_, panel, well) = grounds(theme, environment)[0]
        let white       = Color.white.resolve(in: environment)

        #expect(panel.contrast(with: white) < card.contrast(with: white))
        #expect((1.01 ... 1.25).contains(panel.contrast(with: card)), "\(panel.contrast(with: card))")
        #expect((1.01 ... 1.25).contains(well.contrast(with: panel)), "\(well.contrast(with: panel))")
    }
}
#endif
