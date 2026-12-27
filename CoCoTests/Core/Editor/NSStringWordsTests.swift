import Foundation
import Testing
@testable import CoCo

@Suite("Words of a text")
struct NSStringWordsTests {

    @Test("A word is found by whole characters, with what is between it and the caret", arguments: [
        // Before the caret, and after it.
        ("let ab|", "ab", ""),
        ("foo_bar.baz2|.b", "baz2", ".b"),
        ("foo.|  bar", "foo.", "  bar"),
        ("a+b|+c", "b", "+c"),
        ("a\n|\nb", "a\n", "\nb"),
        ("one 🚀 |🚀 two three", "one 🚀 ", "🚀 two"),
        ("a👩🏽‍💻.|👩🏽‍💻", "a👩🏽‍💻.", "👩🏽‍💻"),
        ("e\u{301}te\u{301}|日本", "e\u{301}te\u{301}", "日本"),
        ("|", "", ""),
    ])
    func words(marked: String, before: String, after: String) {
        let page  = MarkedPage(marked)
        let text  = page.text as NSString
        let caret = page.selections[0].location
        #expect(text.word(from: caret, isForward: false) == NSRange(location: caret - before.utf16.count, length: before.utf16.count))
        #expect(text.word(from: caret, isForward: true) == NSRange(location: caret, length: after.utf16.count))
    }

    @Test("A range that is out of the text, or cuts a character in two, is one that does not", arguments: [
        // The emoji is seven units long.
        (NSRange(location: 3, length: 0), NSRange(location: 1, length: 0)),
        (NSRange(location: 3, length: 2), NSRange(location: 1, length: 7)),
        (NSRange(location: 0, length: 3), NSRange(location: 0, length: 8)),
        (NSRange(location: 1, length: 7), NSRange(location: 1, length: 7)),
        (NSRange(location: 8, length: 1), NSRange(location: 8, length: 1)),
        (NSRange(location: 9, length: 0), NSRange(location: 9, length: 0)),
        (NSRange(location: 8, length: 9), NSRange(location: 8, length: 1)),
        (NSRange(location: 99, length: 9), NSRange(location: 9, length: 0)),
        (NSRange(location: 8, length: -3), NSRange(location: 8, length: 0)),
        (NSRange(location: -4, length: 2), NSRange(location: 0, length: 0)),
    ])
    func whole(range: NSRange, expected: NSRange) {
        #expect(("a👩🏽‍💻b" as NSString).whole(range) == expected)
    }

    @Test("Ranges that overlap are one, and two that only touch stay two unless one is a caret")
    func merges() {
        let ranges = [(9, 3), (0, 3), (1, 1), (2, 3), (5, 2), (12, 0), (20, 0), (20, 0), (9, 0), (30, 0), (30, 2)]
        let merged = [(0, 5), (5, 2), (9, 3), (20, 0), (30, 2)]
        #expect(ranges.map { NSRange(location: $0.0, length: $0.1) }.merged == merged.map { NSRange(location: $0.0, length: $0.1) })
        #expect([NSRange]().merged.isEmpty)
    }
}
