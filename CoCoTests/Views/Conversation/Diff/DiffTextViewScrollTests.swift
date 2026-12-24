#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Scrolling through a file's changes")
struct DiffTextViewScrollTests {

    private func shown() throws -> (DiffTextView, NSScrollView, DiffDocument) {
        let hunks = (0 ..< 20).map { hunk in
            "@@ -\(hunk * 100 + 1),20 +\(hunk * 100 + 1),20 @@\n" + (0 ..< 20).map { "+let value\($0) = \(hunk)\n" }.joined()
        }.joined()
        let patch    = try #require(GitFilePatch.files(in: "diff --git a/A.swift b/A.swift\n+++ b/A.swift\n" + hunks)["A.swift"])
        let document = DiffDocument(path: "A.swift", patch: patch)
        let scroll   = NSScrollView(frame: NSRect(x: 0, y: 0, width: 700, height: 600))
        let text     = DiffTextView.make()
        text.frame          = scroll.bounds
        scroll.documentView = text
        text.show(document, family: .menlo, pointSize: 12)
        text.show(reviewed: [], notes: [])
        text.layoutManager.map { $0.ensureLayout(for: $0.textContainers[0]) }
        text.sizeToFit()
        return (text, scroll, document)
    }

    private func scroll(_ scroll: NSScrollView, _ text: DiffTextView) {
        for step in 0 ..< 50 {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: step * 4))
            text.placePill()
            text.placeReview()
        }
    }

    @Test("The selection is made into a piece once, however far it scrolls, and again when it is another one")
    func makesOnePiece() throws {
        let (text, scroll, document) = try shown()
        text.setSelectedRange(document.range(of: 0 ..< document.lines.count))
        self.scroll(scroll, text)
        #expect(text.pieceCount == 1)

        text.setSelectedRange(document.range(of: 1 ..< 3))
        self.scroll(scroll, text)
        #expect(text.pieceCount == 2)
        // What is taken is made then, of the lines as they are.
        #expect(text.selectedPiece?.piece.text == "let value0 = 0\nlet value1 = 0")

        let other = DiffDocument(path: "B.swift", patch: GitFilePatch(newFile: "one\ntwo\nthree\n"))
        text.show(other, family: .menlo, pointSize: 12)
        text.setSelectedRange(other.range(of: 1 ..< 3))
        #expect(text.selectedPiece?.piece.text == "two\nthree")
    }

    @Test("The buttons of the hunks move with their lines and are not made anew")
    func keepsToggles() throws {
        let (text, scroll, _) = try shown()
        text.placeReview()
        let toggle = try #require(text.toggles[1])
        let image  = try #require(toggle.image)
        self.scroll(scroll, text)
        #expect(text.toggles[1] === toggle)
        #expect(toggle.image === image)
        #expect(toggle.accessibilityLabel() == "Reviewed, lines 101 to 120")

        text.show(reviewed: [1], notes: [])
        #expect(toggle.image !== image)
        #expect(toggle.accessibilityValue() as? Int == 1)
    }
}
#endif
