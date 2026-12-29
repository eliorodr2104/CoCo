#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("A file's lines laid out by another thread")
struct DiffTextLayoutTests {

    private func file(_ path: String, lines: Int) -> DiffDocument {
        // Some of them too long for the narrower of the widths below.
        let text = (0 ..< lines).map { "let entry\($0) = Entry(name: \"token\"\($0 % 3 == 0 ? ", limit: 7, kind: .account, isKept: true" : ""))\n" }.joined()
        return DiffDocument(path: path, patch: GitFilePatch(newFile: text))
    }

    /// As a list has it, as high as its lines.
    private func view(_ layout: DiffTextLayout? = nil) -> DiffTextView {
        let text = DiffTextView.make(layout)
        text.isVerticallyResizable = false
        return text
    }

    @Test("A view made of them has nothing left to lay out, and is what one that does it by itself is")
    func handsOver() async throws {
        let document = file("A.swift", lines: 600)
        let text     = view(await DiffTextLayout.laidOut(document, family: .menlo, pointSize: 12, width: 520))
        let manager  = try #require(text.layoutManager)
        text.show(document, family: .menlo, pointSize: 12)
        text.setFrameSize(NSSize(width: 520, height: 100))
        #expect(manager.firstUnlaidCharacterIndex() == document.text.utf16.count)

        let plain = view()
        plain.show(document, family: .menlo, pointSize: 12)
        plain.setFrameSize(NSSize(width: 520, height: 100))
        #expect(text.textStorage?.isEqual(to: plain.attributedString()) == true)
        // Asked the first, it says what it was given. Of any other width it lays them out again.
        for width in [520, 380, 760] as [CGFloat] {
            #expect(text.height(forWidth: width) == plain.height(forWidth: width))
        }
        #expect(text.height(forWidth: 380) > text.height(forWidth: 760))
    }

    @Test("They stay laid out as its frame is rounded to pixels, and are laid out again for another width")
    func keepsThemOnItsWay() throws {
        let document = file("A.swift", lines: 60)
        let text     = view()
        let manager  = try #require(text.layoutManager)
        text.show(document, family: .menlo, pointSize: 12)
        let height   = text.height(forWidth: 620)
        // What was left to lay out was laid out as it was drawn, and scrolled the list that it was opening in.
        for width in [620.5, 620, 619.5, 620.5] as [CGFloat] {
            text.setFrameSize(NSSize(width: width, height: height))
            #expect(manager.firstUnlaidCharacterIndex() == document.text.utf16.count, "\(width)")
        }
        text.setFrameSize(NSSize(width: 621.5, height: height))
        #expect(manager.firstUnlaidCharacterIndex() < document.text.utf16.count)
    }

    @Test("Another file takes the place of the one it was made of")
    func showsAnother() async {
        let text  = view(await DiffTextLayout.laidOut(file("A.swift", lines: 600), family: .menlo, pointSize: 12, width: 520))
        let other = file("B.swift", lines: 3)
        text.show(other, family: .menlo, pointSize: 12)
        #expect(text.document == other && text.string == other.text)
    }

    @Test("Only a file of many lines is worth another thread")
    func isLong() {
        #expect(!DiffTextLayout.isLong(file("A.swift", lines: 40)))
        #expect(DiffTextLayout.isLong(file("A.swift", lines: DiffDocument.maximumLines)))
        #expect(!DiffTextLayout.isLong(file("A.swift", lines: 0)))
    }
}
#endif
