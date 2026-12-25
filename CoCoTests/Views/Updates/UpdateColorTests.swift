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
}
#endif
