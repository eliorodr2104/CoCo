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
            text.followScroll()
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

    /// Lays all of it out, and waits for what was moved by that to be in its place.
    private func settle(_ text: DiffTextView) async {
        text.layoutManager.map { $0.ensureLayout(for: $0.textContainers[0]) }
        while text.awaitsPlacing { await Task.yield() }
    }

    @Test("The review is placed again only for other lines in sight, and the pill at every step")
    func placesReviewForOtherLines() async throws {
        let (text, scroll, document) = try shown()
        text.setSelectedRange(document.range(of: 0 ..< document.lines.count))
        func go(to y: CGFloat) {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
            text.followScroll()
        }
        let start  = try #require(text.frame(ofLine: 5)).minY + 1
        go(to: start)
        await settle(text)
        let toggle = try #require(text.toggles[1])
        let place  = toggle.frame.origin
        let sight  = try #require(text.placed)
        let pill   = try #require(text.subviews.compactMap { $0 as? ActionPill }.first { !$0.isHidden })
        let pillY  = pill.frame.minY

        // Moved by hand, it is back in its place once the review is placed again.
        func move() { toggle.setFrameOrigin(.zero) }
        move()
        go(to: start + 2)
        #expect(text.placed == sight)
        #expect(toggle.frame.origin == .zero)
        #expect(pill.frame.minY == pillY + 2)
        go(to: start + 2 * DiffTextView.lineHeight)
        #expect(text.placed != sight)
        #expect(toggle.frame.origin == place)

        // What changes under the same lines does not wait for a scroll.
        move()
        text.show(reviewed: [1], notes: [])
        #expect(toggle.frame.origin == place)
        text.setFrameSize(NSSize(width: text.frame.width - 40, height: text.frame.height))
        #expect(text.toggles[1]?.frame.origin == CGPoint(x: place.x - 40, y: place.y))
    }

    @Test("A note begun or taken off moves what is under it with no scroll, and another file starts over")
    func placesReviewAfterEdits() async throws {
        let (text, _, document) = try shown()
        await settle(text)
        let before = try #require(text.toggles[1]).frame.minY

        let note   = try #require(DiffNote(on: 2 ..< 3, of: document, in: .uncommitted))
        text.show(reviewed: [], notes: [note])
        await settle(text)
        let height = try #require(text.noteHeights[2])
        #expect(height > 0)
        #expect(text.toggles[1]?.frame.minY == before + height)
        #expect(text.noteViews[note.id]?.frame.minY == text.frame(ofLine: 2)?.maxY)

        text.show(reviewed: [], notes: [])
        await settle(text)
        #expect(text.toggles[1]?.frame.minY == before)

        // With as many lines in sight as before, whatever was placed is not where it goes now.
        let other = DiffDocument(path: "B.swift", patch: GitFilePatch(newFile: String(repeating: "let value = 0\n", count: document.lines.count)))
        text.show(other, family: .menlo, pointSize: 12)
        text.followScroll()
        #expect(text.placed?.hasToggles == false)
        #expect(text.toggles.isEmpty)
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
