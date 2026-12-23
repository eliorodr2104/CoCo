#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import CoCo

@Suite("CoCoTheme")
struct CoCoThemeTests {

    @Test("Keeps six built-in themes with standard developer names")
    func expectedLineup() {
        #expect(CoCoTheme.allCases.count == 6)
        #expect(CoCoTheme.allCases == [.graphite, .tokyoNight, .nord, .monokai, .gruvbox, .solarized])
        #expect(Set(CoCoTheme.allCases.map(\.id)).count == 6)
        #expect(Set(CoCoTheme.allCases.map(\.title)).count == 6)
        #expect(CoCoTheme.solarized.prefersLightAppearance)
    }

    @Test("Migrates legacy theme identifiers and falls back safely")
    func legacyDecoding() throws {
        let decoder = JSONDecoder()

        let mapped: [(String, CoCoTheme)] = [
            ("midnight", .tokyoNight),
            ("forest",   .monokai),
            ("amber",    .gruvbox),
            ("paper",    .solarized),
            ("unknown",  .graphite),
        ]

        for (raw, expected) in mapped {
            let decoded = try decoder.decode(CoCoTheme.self, from: Data("\"\(raw)\"".utf8))
            #expect(decoded == expected)
        }
    }

    @Test("Resolves all four color assets for every theme")
    func assetsExistInBundle() {
        for theme in CoCoTheme.allCases {
            for colorName in [
                theme.groundColorName,
                theme.surfaceColorName,
                theme.bubbleColorName,
                theme.accentColorName,
            ] {
                #expect(
                    NSColor(named: NSColor.Name(colorName)) != nil,
                    "Missing color asset \(colorName)"
                )
            }
        }
    }
}
#endif
