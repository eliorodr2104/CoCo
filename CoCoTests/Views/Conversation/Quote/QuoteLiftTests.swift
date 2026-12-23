#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Quote lift")
struct QuoteLiftTests {

    private func word(_ page: CGRect, _ card: CGRect) -> QuoteLift.Word {
        QuoteLift.Word(page: page, card: card)
    }

    private func box(_ x: CGFloat, _ y: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: 40, height: 16)
    }

    @Test("Words keep their punctuation and their place in the text")
    func partsWords() {
        let text  = "Why now?\n  Later, maybe."
        let words = QuoteWord.words(in: text)
        #expect(words.map(\.text) == ["Why", "now?", "Later,", "maybe."])
        #expect(words.map { (text as NSString).substring(with: $0.range) } == words.map(\.text))
    }

    @Test("A word finds itself past marks only one side has, and never goes back")
    func pairsWords() {
        let page = QuoteWord.words(in: "the store keeps the token")
        let card = QuoteWord.words(in: "**the** `store` keeps the token")
        let pairs = QuoteWord.pairs(from: page, to: card)
        #expect(pairs.map { page[$0.source].text } == ["the", "store", "keeps", "the", "token"])
        #expect(pairs.map(\.source) == [0, 1, 2, 3, 4])
        #expect(QuoteWord.pairs(from: page, to: QuoteWord.words(in: "nothing alike")).isEmpty)
    }

    @Test("Words that share a line in both places leave together")
    func groupsLines() {
        let words = QuoteLift.routed([
            word(box(0, 0), box(0, 0)), word(box(50, 0), box(50, 0)),
            word(box(0, 20), box(0, 20)),
        ], to: CGPoint(x: 200, y: 100))
        #expect(words.map(\.group) == [0, 0, 1])
        #expect(words.map(\.flies) == [true, true, true])
    }

    @Test("Words that would run over others, or are not on the page, do not fly")
    func keepsWordsApart() {
        let words = QuoteLift.routed([
            word(box(0, 0), box(0, 40)),
            // Up through the first as that one comes down.
            word(box(0, 40), box(0, 0)),
            word(.null, box(50, 0)),
        ], to: .zero)
        #expect(words.map(\.flies) == [true, false, false])
    }

    @Test("Glyphs taken off a row come back as they were")
    func returnsGlyphs() {
        let font = NSFont.systemFont(ofSize: 13)
        let text = NSMutableAttributedString(string: "plain ", attributes: [.font: font, .foregroundColor: NSColor.labelColor])
        text.append(NSAttributedString(string: "link", attributes: [.font: font, .foregroundColor: NSColor.linkColor, .underlineStyle: 1]))
        let storage = NSTextStorage(attributedString: text)
        let ghost   = QuoteGhostView()
        ghost.take(NSRange(location: 2, length: 3), of: storage)
        ghost.take(NSRange(location: 6, length: 4), of: storage)
        #expect(storage.attribute(.foregroundColor, at: 7, effectiveRange: nil) as? NSColor == .clear)
        ghost.giveBack()
        #expect(storage.isEqual(to: text))
    }

    @Test("The shader is in the app and takes what the layer hands it")
    func hasShader() {
        #expect(QuoteLiftRenderer.shared != nil)
        #expect(MemoryLayout<QuoteLiftRenderer.Word>.stride == 48)
        #expect(MemoryLayout<QuoteLiftRenderer.Uniforms>.stride == 64)
    }
}
#endif
