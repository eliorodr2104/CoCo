#if os(macOS)
import AppKit
import CodeEditTextView
import Testing
@testable import CoCo

/// The boxes around what the search found: what they are over and under, and how they come.
@MainActor
@Suite("Search marks", .serialized, .timeLimit(.minutes(1)))
final class SearchMarksTests: EditorBench {

    private func boxes(in surface: CodeEditorSurface) throws -> [CAShapeLayer] {
        try #require(surface.canvas.layer?.sublayers).compactMap { $0 as? CAShapeLayer }
    }

    private func shines(_ surface: CodeEditorSurface) throws -> Bool {
        try boxes(in: surface).contains { $0.animation(forKey: "glow") != nil }
    }

    @Test("The boxes are over the selection and under the characters, with all of their line in the row")
    func layers() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        place(surface)
        document.search.open()
        document.search.query.words = "line"
        try await wait { document.search.places.count == 400 }

        // The rows are made anew as others come into sight, and are to stay over the boxes.
        for line in [1, 200] {
            surface.reveal(line: line, column: 1)
            surface.canvas.layoutSubtreeIfNeeded()
            surface.canvas.display()
            let layers = try #require(surface.canvas.layer?.sublayers)
            let boxes  = try boxes(in: surface)
            let rows   = views(LineFragmentView.self, in: surface).compactMap(\.layer)
            let last   = try #require(boxes.compactMap(layers.firstIndex(of:)).max())
            let first  = try #require(rows.compactMap(layers.firstIndex(of:)).min())
            // What the text view draws itself is at the depth of 0 too: any deeper, and the selection is over them.
            #expect(boxes.count == 2 && boxes.allSatisfy { $0.zPosition == 0 && $0.strokeColor != nil })
            #expect(last < first)
        }

        document.search.next()
        let one    = try #require(try boxes(in: surface).first { $0.lineWidth > 1 })
        let box    = try #require(one.path?.boundingBoxOfPath)
        let line   = try #require(surface.line(at: surface.selection.location))
        let row    = try #require(surface.frame(of: line..<(line + 1)))
        let stroke = box.insetBy(dx: -one.lineWidth / 2, dy: -one.lineWidth / 2)
        #expect(stroke.minY >= row.minY && stroke.maxY <= row.maxY)
    }

    @Test("They shine once as they come, and not as the person goes on, or types more of the same words")
    func glows() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "one two one two\n", in: folder)
        place(surface)
        let search = document.search
        func look(for words: String) async throws {
            search.query.words = words
            try await wait { !search.isLooking }
        }
        func rest() throws {
            for box in try boxes(in: surface) { box.removeAnimation(forKey: "glow") }
        }
        let glows = !MotionPreferences.reducesMotion

        search.open()
        try await look(for: "o")
        #expect(try shines(surface) == glows)
        let pulse = try boxes(in: surface).first?.animation(forKey: "glow")
        #expect(pulse.map { $0.isRemovedOnCompletion && $0.repeatCount == 0 } ?? !glows)

        try rest()
        try await look(for: "one")
        search.next()
        #expect(try !shines(surface))

        try await look(for: "two")
        #expect(try shines(surface) == glows)
        try rest()
        search.close()
        #expect(try !shines(surface))
        search.open()
        try await wait { !search.isLooking }
        #expect(try shines(surface) == glows)
    }
}
#endif
