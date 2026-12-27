import Foundation
import Testing
@testable import CoCo

@Suite("Brackets of a text")
struct NSStringBracketsTests {

    @Test("A bracket and the one it goes with are found from each other, over pairs of the same kind", arguments: [
        ("(a)", 0, 2),
        ("{ { } ] }", 0, 8),
        ("👩🏽‍💻[[1], [2]]", 7, 16),
        ("{}", 0, 1),
    ])
    func pairs(text: String, open: Int, close: Int) {
        let text = text as NSString
        let all  = NSRange(location: 0, length: text.length)
        #expect(text.bracket(matching: open, in: all) == close)
        #expect(text.bracket(matching: close, in: all) == open)
    }

    @Test("There is none for another character, without an end, or outside of what is looked at", arguments: [
        ("(a)", 1, NSRange(location: 0, length: 3)),
        ("((a)", 0, NSRange(location: 0, length: 4)),
        ("a))", 2, NSRange(location: 0, length: 3)),
        ("(abc)", 0, NSRange(location: 0, length: 4)),
        ("(abc)", 4, NSRange(location: 1, length: 4)),
        ("(abc)", 0, NSRange(location: 1, length: 4)),
        ("(abc)", -1, NSRange(location: 0, length: 5)),
        ("", 0, NSRange(location: 0, length: 0)),
    ])
    func none(text: String, place: Int, part: NSRange) {
        #expect((text as NSString).bracket(matching: place, in: part) == nil)
    }
}
