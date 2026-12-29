#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Rows of the editor", .serialized, .timeLimit(.minutes(1)))
final class EditorRowsTests: EditorBench {

    /// Where a line in sight is, and each of its rows.
    private struct Line: Equatable {

        let index : Int
        let top   : CGFloat
        let height: CGFloat
        let rows  : [NSRange]
        let widths: [CGFloat]
    }

    /// Short lines, and every third one long.
    private static let text = (1...90).map { $0 % 3 == 0 ? words + "\n" : "let line = \($0)\n" }.joined()

    private func canvas(of surface: CodeEditorSurface) throws -> CodeTextView {
        window.layoutIfNeeded()
        surface.canvas.layoutSubtreeIfNeeded()
        return try #require(surface.canvas as? CodeTextView)
    }

    private func lines(in surface: CodeEditorSurface) throws -> [Line] {
        try canvas(of: surface).madeLines.map { line in
            let rows = Array(line.data.lineFragments)
            return Line(
                index : line.index,
                top   : line.yPos,
                height: line.height,
                rows  : rows.map(\.range),
                widths: rows.map(\.data.width)
            )
        }
    }

    /// The rows themselves, by the line they are of.
    private func rows(in surface: CodeEditorSurface) throws -> [Int: [LineFragment]] {
        Dictionary(uniqueKeysWithValues: try canvas(of: surface).madeLines.map { ($0.index, $0.data.lineFragments.map(\.data)) })
    }

    /// The colour a line begins with.
    private func color(of line: Int, in surface: CodeEditorSurface) throws -> NSColor? {
        guard case .text(let row) = try rows(in: surface)[line]?.first?.contents.first?.data,
              let run = (CTLineGetGlyphRuns(row) as? [CTRun])?.first else { return nil }

        return (CTRunGetAttributes(run) as NSDictionary)[NSAttributedString.Key.foregroundColor] as? NSColor
    }

    @Test("At any width the lines are as in an editor that was never wider or narrower")
    func resizes() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: Self.text, in: folder).surface
        let host    = place(surface)
        var seen: [(width: CGFloat, lines: [Line])] = []
        for width in [CGFloat(419), 380, 260, 261, 330, 120, 420] {
            host.frame.size.width = width
            seen.append((width, try lines(in: surface)))
        }
        for (width, lines) in seen {
            let fresh = try await editor(of: Self.text, named: "Fresh.swift", in: folder).surface
            place(fresh, width: width)
            #expect(try lines == self.lines(in: fresh), "\(width)")
        }
    }

    @Test("A line that breaks where it did keeps its rows, and no other does")
    func keepsRows() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: Self.text, in: folder).surface
        let host    = place(surface)
        let wide    = try rows(in: surface)
        #expect(wide.count > 6)

        host.frame.size.width = 260
        let narrow  = try rows(in: surface)
        #expect(!narrow.isEmpty && narrow.count < wide.count)
        for (line, rows) in narrow {
            #expect((rows.map(\.id) == wide[line]?.map(\.id)) == (line % 3 != 2), "\(line)")
        }
    }

    @Test("What is typed, another theme and another font are in lines that kept their rows")
    func makesRowsAnew() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: Self.text, in: folder).surface
        let host    = place(surface)
        let keyword = { (theme: CoCoTheme, appearance: ColorScheme) in
            EditorThemeMapper.palette(for: theme, appearance: appearance).syntax[.keyword].map { NSColor($0) }
        }
        try await wait { (try? color(of: 0, in: surface)) == keyword(.graphite, .light) }
        host.frame.size.width = 400
        #expect(try color(of: 0, in: surface) == keyword(.graphite, .light))

        // The first lines are out of sight at this.
        surface.reveal(line: 80, column: 1)
        surface.show(EditorStyle(theme: .nord, appearance: .dark, typography: .default), isEditable: true)
        surface.reveal(line: 1, column: 1)
        #expect(try color(of: 0, in: surface) == keyword(.nord, .dark))

        // As many characters as before.
        let kept = try rows(in: surface)[0]?.map(\.id)
        surface.apply([TextEdit(range: NSRange(location: 0, length: 3), text: "// ")])
        #expect(try rows(in: surface)[0]?.map(\.id) != kept)
        surface.apply([TextEdit(range: NSRange(location: 0, length: 3), text: "let")])

        let large = EditorStyle(theme: .nord, appearance: .dark, typography: EditorTypography(size: 18))
        surface.show(large, isEditable: true)
        let fresh = try await editor(of: Self.text, named: "Fresh.swift", in: folder).surface
        let seen  = try lines(in: surface)
        fresh.show(large, isEditable: true)
        place(fresh, width: 400)
        #expect(try seen == lines(in: fresh))
    }

    @Test("The numbers follow what others write above them, also where the lines keep their rows and their place")
    func numbersFollow() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: Self.words + "\n" + Self.lines, named: "Notes.md", in: folder, isPreview: true).surface
        place(surface)
        let first   = try #require(rows(in: surface)[0]).count
        let scroll  = try #require(surface.view as? NSScrollView)
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 3_000))
        scroll.reflectScrolledClipView(scroll.contentView)
        let before  = try rows(in: surface)
        // A view in a window that is never shown always says it has to be drawn. Its layer tells.
        let view    = try #require(views(LineNumbers.self, in: surface).first)
        view.wantsLayer = true
        let numbers = try #require(view.layer)
        numbers.displayIfNeeded()
        #expect(!numbers.needsDisplay())

        // As many lines as there were rows: all that is in sight stays, but for the numbers.
        let long  = NSRange(location: 0, length: (Self.words as NSString).length + 1)
        surface.apply([TextEdit(range: long, text: String(repeating: "one\n", count: first))])
        let after = try rows(in: surface)
        let line  = try #require(before.keys.sorted().dropFirst(10).first)
        #expect(first > 1 && scroll.contentView.bounds.minY == 3_000)
        #expect(before[line]?.map(\.id) == after[line + first - 1]?.map(\.id))
        #expect(numbers.needsDisplay())
    }
}
#endif
