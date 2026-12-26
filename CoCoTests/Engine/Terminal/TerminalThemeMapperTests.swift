import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Terminal colours")
struct TerminalThemeMapperTests {

    nonisolated private static let appearances: [ColorScheme] = [.light, .dark]

    @Test("Each theme and appearance has a whole palette of its own")
    func distinct() {
        let palettes = CoCoTheme.allCases.flatMap { theme in
            Self.appearances.map { TerminalThemeMapper.palette(for: theme, appearance: $0) }
        }
        #expect(palettes.count == 12)
        #expect(Set(palettes).count == 12)
        #expect(palettes.allSatisfy { $0.ansi.count == 16 })
    }

    @Test("Everything written can be read on its ground", arguments: CoCoTheme.allCases, appearances)
    func contrast(_ theme: CoCoTheme, _ appearance: ColorScheme) {
        let palette = TerminalThemeMapper.palette(for: theme, appearance: appearance)
        #expect(palette.foreground.contrast(with: palette.background) >= 4.5)
        #expect(palette.selectionText.contrast(with: palette.selection) >= 4.5)
        #expect(palette.selection.contrast(with: palette.background) >= 1.3)
        #expect(palette.cursor.contrast(with: palette.background) >= 3)
        #expect(palette.cursorText.contrast(with: palette.cursor) >= 4)
        for (index, color) in palette.ansi.enumerated() where index != 0 {
            #expect(color.contrast(with: palette.background) >= (index == 8 ? 3 : 4.5), "ANSI \(index)")
        }
    }

    @Test("Ground and cursor are the theme's own in the asset catalog", arguments: CoCoTheme.allCases, appearances)
    func matchesAssets(_ theme: CoCoTheme, _ appearance: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = appearance
        let palette = TerminalThemeMapper.palette(for: theme, appearance: appearance)
        for (color, name) in [(palette.background, theme.groundColorName), (palette.cursor, theme.accentColorName)] {
            let asset = Color(name).resolve(in: environment)
            #expect(abs(color.red - asset.red) < 0.003, "\(name)")
            #expect(abs(color.green - asset.green) < 0.003, "\(name)")
            #expect(abs(color.blue - asset.blue) < 0.003, "\(name)")
        }
    }
}
