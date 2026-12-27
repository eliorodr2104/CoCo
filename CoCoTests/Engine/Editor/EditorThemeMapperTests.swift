import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Editor colours")
struct EditorThemeMapperTests {

    nonisolated private static let appearances: [ColorScheme] = [.light, .dark]

    /// What a colour of the chat is on screen, in the appearance the chat is drawn in.
    private func seen(_ color: NSColor, _ appearance: ColorScheme) throws -> [CGFloat] {
        var parts: [CGFloat] = []
        try #require(NSAppearance(named: appearance == .dark ? .darkAqua : .aqua)).performAsCurrentDrawingAppearance {
            guard let color = color.usingColorSpace(.sRGB) else { return }

            parts = [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
        }
        return parts
    }

    private func isAlike(_ color: Color.Resolved, _ other: NSColor, _ appearance: ColorScheme) throws -> Bool {
        let parts = try seen(other, appearance)
        return zip([color.red, color.green, color.blue, color.opacity].map(CGFloat.init), parts).allSatisfy { abs($0 - $1) < 0.004 }
            && parts.count == 4
    }

    @Test("Code has the very colours it has in the chat, light and dark", arguments: CoCoTheme.allCases, appearances)
    func matchesTheChat(_ theme: CoCoTheme, _ appearance: ColorScheme) throws {
        let palette = EditorThemeMapper.palette(for: theme, appearance: appearance)
        for kind in CodeToken.Kind.allCases {
            #expect(try isAlike(try #require(palette.syntax[kind]), TranscriptColors.syntax(kind), appearance), "\(kind)")
        }
        #expect(try isAlike(palette.text, .labelColor, appearance))
        #expect(try isAlike(palette.caret, TranscriptColors.accent(theme), appearance))
    }

    @Test("Each theme has a palette of its own, light and dark, on the terminal's ground")
    func distinct() {
        let palettes = CoCoTheme.allCases.flatMap { theme in
            Self.appearances.map { appearance in
                let palette = EditorThemeMapper.palette(for: theme, appearance: appearance)
                #expect(palette.ground == TerminalThemeMapper.palette(for: theme, appearance: appearance).background)
                return palette
            }
        }
        #expect(palettes.count == 12 && Set(palettes).count == 12)
    }

    @Test("Every kind of word can be read on its ground, on the line the caret is in, and in the chat", arguments: CoCoTheme.allCases, appearances)
    func contrast(_ theme: CoCoTheme, _ appearance: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = appearance
        let palette = EditorThemeMapper.palette(for: theme, appearance: appearance)
        let grounds = [palette.ground, palette.currentLine, Color(theme.surfaceColorName).resolve(in: environment)]
        for ground in grounds {
            #expect(palette.text.over(ground).contrast(with: ground) >= 4.5)
            for (kind, color) in palette.syntax { #expect(color.contrast(with: ground) >= 4.5, "\(kind)") }
        }
        // To be seen, and no more than that.
        #expect((1.03...1.3).contains(palette.currentLine.contrast(with: palette.ground)))
        #expect(palette.caret.contrast(with: palette.ground) >= 3)
    }

    @Test("What is selected can be read, and is seen to be selected", arguments: CoCoTheme.allCases, appearances)
    func selection(_ theme: CoCoTheme, _ appearance: ColorScheme) {
        let palette = EditorThemeMapper.palette(for: theme, appearance: appearance)
        #expect(palette.text.over(palette.selection).contrast(with: palette.selection) >= 4.5)
        for (kind, color) in palette.syntax { #expect(color.contrast(with: palette.selection) >= 3.5, "\(kind)") }
        #expect(palette.selection.contrast(with: palette.ground) >= 1.2)
    }
}
