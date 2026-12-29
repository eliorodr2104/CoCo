import Foundation
import Testing
@testable import CoCo

struct LineShiftTests {

    private func shift(_ text: String, _ selections: NSRange...) -> LineShift {
        LineShift(text: text as NSString, selections: selections)
    }

    private func made(_ change: LineShift.Change?, of text: String) -> String? {
        change.map { change in
            change.edits.reversed().reduce(into: text) { $0 = ($0 as NSString).replacingCharacters(in: $1.range, with: $1.text) }
        }
    }

    private func caret(_ location: Int) -> NSRange { NSRange(location: location, length: 0) }

    @Test("A line changes places with the one above or below, the last with no break too", arguments: [
        ("a\nb\nc\n", 2, true, "b\na\nc\n", 0),
        ("a\nb\nc\n", 2, false, "a\nc\nb\n", 4),
        ("a\nb", 2, true, "b\na", 0),
        ("a\nb", 0, false, "b\na", 2),
        ("a\r\nb", 3, true, "b\r\na", 0),
        ("a\n", 2, true, "\na", 0),
    ])
    func moves(text: String, at: Int, up: Bool, result: String, then: Int) {
        let change = shift(text, caret(at)).moved(up: up)
        #expect(made(change, of: text) == result)
        #expect(change?.selections == [caret(then)])
    }

    @Test("There is nowhere to go above the first line or below the last")
    func staysAtTheEnds() {
        #expect(shift("a\nb", caret(0)).moved(up: true) == nil)
        #expect(shift("a\nb", caret(2)).moved(up: false) == nil)
    }

    @Test("Selected lines move together and stay selected")
    func movesBlock() {
        let change = shift("a\nb\nc\n", NSRange(location: 0, length: 4)).moved(up: false)
        #expect(made(change, of: "a\nb\nc\n") == "c\na\nb\n")
        #expect(change?.selections == [NSRange(location: 2, length: 4)])
    }

    @Test("A caret's line is written again under it, a selection again after itself")
    func duplicates() {
        for (text, at, result, then) in [("a\nb\n", 0, "a\na\nb\n", 2), ("a\nb", 2, "a\nb\nb", 4)] {
            let change = shift(text, caret(at)).duplicated(lineBreak: "\n")
            #expect(made(change, of: text) == result)
            #expect(change.selections == [caret(then)])
        }
        let change = shift("one two", NSRange(location: 0, length: 3)).duplicated(lineBreak: "\n")
        #expect(made(change, of: "one two") == "oneone two")
        #expect(change.selections == [NSRange(location: 3, length: 3)])
    }
}
