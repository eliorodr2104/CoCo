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

    @Test("Light accents are readable as small text on both of their theme's grounds", arguments: [CoCoTheme.tokyoNight, .solarized])
    func lightAccentContrast(theme: CoCoTheme) throws {
        let accent = try luminance(of: theme.accentColorName)
        for name in [theme.groundColorName, theme.surfaceColorName] {
            let ratio = try (luminance(of: name) + 0.05) / (accent + 0.05)
            #expect(ratio >= 4.5, "\(theme.title) on \(name): \(ratio)")
        }
    }

    /// WCAG relative luminance of a color asset in the light appearance.
    private func luminance(of name: String) throws -> Double {
        let light = try #require(NSAppearance(named: .aqua))
        var color: NSColor?
        light.performAsCurrentDrawingAppearance {
            color = NSColor(named: name)?.usingColorSpace(.sRGB)
        }
        let resolved = try #require(color)
        let linear   = [resolved.redComponent, resolved.greenComponent, resolved.blueComponent].map { value in
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
}
#endif
