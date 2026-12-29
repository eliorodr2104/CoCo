import Foundation
import Testing
@testable import CoCo

@Suite("Line block")
struct LineBlockTests {

    private func edited(_ page: MarkedPage, _ edits: (LineBlock) -> [TextEdit]) -> MarkedPage {
        page.after(edits(LineBlock(page.selections, in: page.text as NSString)))
    }

    @Test("Lines go in by a step with what is selected in them, and blank ones among them stay blank", arguments: [
        ("a|b\n", "    a|b\n"),
        ("|ab\n", "    |ab\n"),
        ("‹a\n\n  \nb›\nc\n", "    ‹a\n\n  \n    b›\nc\n"),
        ("a‹\r\nb\r\n›c", "    a‹\r\n    b\r\n›c"),
        ("a\n|\nb", "a\n    |\nb"),
        ("a\n|", "a\n    |"),
        ("|", "    |"),
        ("a|b|\nc\nd|\n", "    a|b|\nc\n    d|\n"),
    ])
    func movesIn(before: String, after: String) {
        #expect(edited(MarkedPage(before)) { $0.movedIn(by: "    ") } == MarkedPage(after))
    }

    @Test("Lines go out by what they have of a step, and the caret stays in its own", arguments: [
        ("|ab\n", "|ab\n"),
        ("a\n|b\n", "a\n|b\n"),
        ("a\n  b|c\n", "a\nb|c\n"),
        ("      |a\n", "  |a\n"),
        ("  |    a\n", "|  a\n"),
        ("\t|\ta\n", "|\ta\n"),
        ("{\n  ‹  a\nb\n\n \tc›\n}\n", "{\n‹a\nb\n\n\tc›\n}\n"),
        ("a\n  |\n", "a\n|\n"),
        ("|", "|"),
    ])
    func movesOut(before: String, after: String) {
        #expect(edited(MarkedPage(before)) { $0.movedOut(by: 4) } == MarkedPage(after))
    }

    @Test("Lines become comments, and text again only when all of them are comments", arguments: [
        ("  a|\n", "//  a|\n"),
        ("//  a|\n", "  a|\n"),
        ("  // a|\n", "   a|\n"),
        ("‹//a\n\nb\n›c\n", "//‹//a\n\n//b\n›c\n"),
        ("‹//a\n\n  //b\n›c\n", "‹a\n\n  b\n›c\n"),
        ("a\n|", "a\n//|"),
        ("/|\n", "///|\n"),
    ])
    func comments(before: String, after: String) {
        #expect(edited(MarkedPage(before)) { $0.commented(from: "//", to: "") } == MarkedPage(after))
    }

    @Test("A comment that has an end gets it in each line, and nothing changes where there are no comments", arguments: [
        ("  <b|>  \n", "<!--  <b|>  -->\n"),
        ("<!--  <b|>  -->\n", "  <b|>  \n"),
        ("‹<p>\n<!--a-->\n›", "<!--‹<p>-->\n<!--<!--a-->-->\n›"),
        ("<!--|>", "<!--<!--|>-->"),
    ])
    func commentsBetween(before: String, after: String) {
        #expect(edited(MarkedPage(before)) { $0.commented(from: "<!--", to: "-->") } == MarkedPage(after))
        #expect(edited(MarkedPage(before)) { $0.commented(from: "", to: "") } == MarkedPage(before))
    }

    @Test("Whatever was done to them is undone by its opposite, with what was selected")
    func comesBack() {
        var chance = SeededGenerator(seed: 7)
        for _ in 0..<4_000 {
            let text   = (0..<Int.random(in: 0...24, using: &chance)).map { _ in
                ["a", "{", " ", "    ", "\t", "\n", "\n", "\r\n", "//", "/*", "*/", "é", "👩🏽‍💻", "\u{2028}"].randomElement(using: &chance)!
            }.joined()
            let length = text.utf16.count
            let places = (0..<4).map { _ in Int.random(in: 0...length, using: &chance) }.sorted()
            let page   = MarkedPage(text: text, selections: [
                NSRange(location: places[0], length: places[1] - places[0]),
                NSRange(location: places[2], length: places[3] - places[2]),
            ])

            #expect(edited(edited(page) { $0.movedIn(by: "  ") }) { $0.movedOut(by: 2) } == page, "\(page)")
            for (open, close) in [("//", ""), ("/*", "*/")] {
                let once = edited(page) { $0.commented(from: open, to: close) }
                // Those that were comments get their marks back at the start of the line, wherever they were before.
                guard once.text.utf16.count > length else { continue }

                #expect(edited(once) { $0.commented(from: open, to: close) } == page, "\(page)")
            }
            let out = edited(page) { $0.movedOut(by: 4) }
            #expect(out.selections.allSatisfy { $0.location >= 0 && $0.upperBound <= out.text.utf16.count }, "\(page)")
        }
    }
}
