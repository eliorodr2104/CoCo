#if os(macOS)
import SwiftUI
import Testing
@testable import CoCo

@Suite("Colours of the update")
struct UpdateColorTests {

    @Test("The words on the prominent button read on every theme", arguments: CoCoTheme.allCases, [ColorScheme.light, .dark])
    func prominent(theme: CoCoTheme, scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let colors = theme.prominent(in: scheme)
        #expect(colors.ink.resolve(in: environment).contrast(with: colors.fill.resolve(in: environment)) >= 4.5)
    }

    @Test("The accent and the amber read on every theme", arguments: CoCoTheme.allCases, [ColorScheme.light, .dark])
    func inks(theme: CoCoTheme, scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        for name in [theme.surfaceColorName, theme.groundColorName] {
            let ground = Color(name).resolve(in: environment)
            for color in [UpdateInk.accent(in: scheme, on: theme), UpdateInk.amberWords(in: scheme, on: theme)] {
                #expect(color.resolve(in: environment).contrast(with: ground) >= 4.5)
            }
            // A sign and a line, not words.
            #expect(UpdateInk.amber(in: scheme).resolve(in: environment).contrast(with: ground) >= 3)
            // The rings and the bars go from either colour to its neighbour.
            for color in [UpdateInk.accent(in: scheme, on: theme), UpdateInk.amber(in: scheme)] {
                let neighbour = UpdateInk.neighbour(of: color, in: scheme).resolve(in: environment)
                #expect(neighbour.contrast(with: ground) >= 3)
            }
        }
    }
}
#endif
