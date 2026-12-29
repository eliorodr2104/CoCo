#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI
import Testing
@testable import CoCo

/// What the person sets for the editor, in one that is open already.
@MainActor
@Suite("Editor style", .serialized, .timeLimit(.minutes(1)))
final class EditorStyleTests: EditorBench {

    private func style(_ change: (inout EditorPreferences) -> Void = { _ in }) -> EditorStyle {
        var preferences = EditorPreferences()
        change(&preferences)
        return EditorStyle(theme: .graphite, appearance: .light, typography: .default, preferences: preferences)
    }

    @Test("Without soft wrap a long line is one row, which can be scrolled to its end and selected there")
    func wraps() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: Self.words + "\nshort\n", in: folder).surface
        let host    = place(surface)
        let canvas  = try #require(surface.canvas as? CodeTextView)
        let scroll  = try #require(surface.view as? NSScrollView)
        func rows() throws -> Int { try #require(canvas.layoutManager.textLineForIndex(0)).data.lineFragments.count }
        #expect(try rows() > 1 && canvas.frame.width == scroll.contentSize.width && !scroll.hasHorizontalScroller)

        surface.show(style { $0.wrapsLines = false }, isEditable: true)
        host.needsLayout = true
        window.layoutIfNeeded()
        let end = try #require(canvas.layoutManager.rectForOffset((Self.words as NSString).length)).maxX
        #expect(try rows() == 1 && scroll.hasHorizontalScroller)
        #expect(end > scroll.contentSize.width && canvas.frame.width >= end)
        // As far as a selection can be drawn.
        #expect(canvas.layoutManager.wrapLinesWidth >= end - canvas.textInsets.left)

        surface.show(style(), isEditable: true)
        host.needsLayout = true
        window.layoutIfNeeded()
        #expect(try rows() > 1 && canvas.frame.width == scroll.contentSize.width && canvas.textInsets.right == 8)
    }

    @Test("A tab is as wide as it is set to be, and the first step in a file as the person has it")
    func indents() async throws {
        let folder  = try ProjectFolder()
        let (document, surface) = try await editor(of: "\ta\n", named: "Tabs.swift", in: folder)
        place(surface)
        let canvas  = try #require(surface.canvas as? CodeTextView)
        let column  = (" " as NSString).size(withAttributes: [.font: style().font]).width
        func tab() throws -> CGFloat { try #require(canvas.layoutManager.rectForOffset(1)).minX - canvas.textInsets.left }
        #expect(try abs(tab() - 4 * column) < 0.1)
        surface.show(style { $0.tabWidth = 8 }, isEditable: true)
        #expect(try abs(tab() - 8 * column) < 0.1)
        surface.takeKeyboard()
        try press("]")
        #expect(document.storage.string == "\t\ta\n")

        let plain = try await editor(of: "a\n", named: "Plain.swift", in: folder)
        place(plain.surface)
        plain.surface.show(style { $0.tabWidth = 2 }, isEditable: true)
        plain.surface.takeKeyboard()
        try press("]")
        #expect(plain.document.storage.string == "  a\n")
    }

    @Test("Line numbers and invisibles come and go, and there is a place for the button without the numbers")
    func shows() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: Self.lines, in: folder).surface
        place(surface)
        let canvas  = try #require(surface.canvas as? CodeTextView)
        let numbers = try #require(views(LineNumbers.self, in: surface).first)
        let width   = numbers.frame.width
        #expect(numbers.showsNumbers && canvas.layoutManager.invisibleCharacterDelegate == nil)

        surface.show(style { $0.showsLineNumbers = false; $0.showsInvisibles = true }, isEditable: true)
        #expect(!numbers.showsNumbers && numbers.frame.width < width && canvas.textInsets.left == numbers.frame.width)
        #expect(numbers.frame.width >= LineNumbers.breakpointLane.upperBound + LineButton.side)
        let invisibles = try #require(canvas.layoutManager.invisibleCharacterDelegate)
        #expect(invisibles.triggerCharacters.isSuperset(of: [0x20, 0x09]))

        surface.show(style(), isEditable: true)
        #expect(numbers.frame.width == width && canvas.layoutManager.invisibleCharacterDelegate == nil)
    }

    @Test("A font without its ligatures is as large as with them, wherever code is", arguments: EditorFontFamily.allCases)
    func ligatures(family: EditorFontFamily) {
        func signs(_ font: NSFont) -> [CGGlyph] {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "a != b", attributes: [.font: font]))
            return (CTLineGetGlyphRuns(line) as? [CTRun] ?? []).flatMap { run in
                var glyphs = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(run))
                CTRunGetGlyphs(run, CFRange(), &glyphs)
                return glyphs
            }
        }
        func alone(_ sign: String, in font: NSFont) -> [CGGlyph] {
            Array(sign.utf16).map { var (unit, glyph) = ($0, CGGlyph(0)); CTFontGetGlyphsForCharacters(font, &unit, &glyph, 1); return glyph }
        }
        let typography = EditorTypography(family: family, usesLigatures: false)
        let font       = typography.font()
        #expect(signs(font) == alone("a != b", in: font))
        #expect(font.fontName == EditorTypography(family: family).font().fontName && font.pointSize == 13)
        #expect(TranscriptStyle(codeFontFamily: family, customCodePointSize: 13, usesLigatures: false).codeFont() == font)
        // The one that has them, where it is installed.
        if family == .jetBrainsMono, family.isInstalled { #expect(signs(family.nsFont(size: 13)) != signs(font)) }
    }
}
#endif
