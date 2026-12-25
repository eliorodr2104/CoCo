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

    @Test("In a list it is as high as its lines, wrapped or not, for as many as a file shows")
    func isAsHighAsItsLines() throws {
        let lines = DiffDocument.maximumLines
        let text  = DiffTextView.make()
        text.isVerticallyResizable = false
        let short = DiffDocument(path: "A.swift", patch: GitFilePatch(newFile: String(repeating: "let value = 0\n", count: lines)))
        text.show(short, family: .menlo, pointSize: 12)

        let clock  = ContinuousClock()
        var height = CGFloat.zero
        let took   = clock.measure { height = text.height(forWidth: 700) }
        #expect(height >= CGFloat(lines) * DiffTextView.lineHeight)
        #expect(took < .seconds(1), "Laying \(lines) lines out took \(took)")
        // SwiftUI asks more than once.
        var again  = CGFloat.zero
        let asked  = clock.measure { again = text.height(forWidth: 700) }
        #expect(again == height && asked < .milliseconds(50))

        let long = DiffDocument(path: "B.swift", patch: GitFilePatch(newFile: String(repeating: "word ", count: 80)))
        text.show(long, family: .menlo, pointSize: 12)
        let wide = text.height(forWidth: 700)
        #expect(text.height(forWidth: 400) > wide)
    }

    @Test("What holds it does not widen it: only SwiftUI does, and the scroll view it is the document of")
    func keepsItsWidth() throws {
        let holder = NSView(frame: .zero)
        let text   = DiffTextView.make()
        holder.addSubview(text)
        text.setFrameSize(NSSize(width: 640, height: 100))
        holder.setFrameSize(NSSize(width: 640, height: 100))
        #expect(text.frame.width == 640)

        let (inScroll, scroll, _) = try shown()
        let before = inScroll.frame.width
        scroll.setFrameSize(NSSize(width: 900, height: 600))
        #expect(inScroll.frame.width == before + 200)
    }

    @Test("A press on the chat closes the card, but not one on the words that open it")
    func closesOverChat() {
        let chat  = TranscriptCollectionView()
        let row   = NSView()
        let link  = ChangesLink(frame: .zero)
        let label = NSView()
        chat.addSubview(row)
        row.addSubview(link)
        link.addSubview(label)
        #expect(DiffCardSurface.closes(row) && DiffCardSurface.closes(chat))
        #expect(!DiffCardSurface.closes(link) && !DiffCardSurface.closes(label))
        #expect(!DiffCardSurface.closes(NSView()) && !DiffCardSurface.closes(nil))
    }
}
#endif
