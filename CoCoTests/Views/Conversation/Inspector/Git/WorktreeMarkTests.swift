import SwiftUI
import Testing
@testable import CoCo

@MainActor
struct WorktreeMarkTests {

    @Test("The state of a worktree can be read on the ground of every theme, light and dark", arguments: CoCoTheme.allCases, [ColorScheme.light, .dark])
    func contrast(theme: CoCoTheme, scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        func luminance(_ color: Color) -> Float {
            let color = color.resolve(in: environment)
            return 0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue
        }

        let ground = luminance(Color(theme.groundColorName))
        // The ground is of the appearance that was asked for.
        #expect((ground > 0.5) == (scheme == .light))
        for kind in WorktreeMark.Kind.allCases {
            let ink   = luminance(kind.color(in: scheme))
            let ratio = (max(ink, ground) + 0.05) / (min(ink, ground) + 0.05)
            #expect(ratio >= 4.5, "\(kind) is \(ratio) to 1")
        }
    }
}
