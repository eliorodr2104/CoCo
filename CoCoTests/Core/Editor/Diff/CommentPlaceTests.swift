import Foundation
import Testing
@testable import CoCo

@Suite("Where commented lines are")
nonisolated struct CommentPlaceTests {

    private static let code = "    let total = items.map(\\.price).reduce(0, +)\n    return total * rate\n"

    private func place(of code: String, near range: NSRange, in text: String) -> (code: String, isOutdated: Bool) {
        let place = CommentPlace(of: code, near: range, in: text as NSString)
        return ((text as NSString).substring(with: place.range), place.isOutdated)
    }

    private func range(of part: String, in text: String) -> NSRange { (text as NSString).range(of: part) }

    @Test("Lines that are as they were are where they are")
    func staysPut() {
        let text = "func sum() {\n\(Self.code)}\n"
        let here = place(of: Self.code, near: range(of: Self.code, in: text), in: text)
        #expect(here == (Self.code, false))
    }

    @Test("What is typed in them leaves them what they are, until most of it is gone")
    func toleratesEdits() {
        let edited = "    let total = items.map(\\.price).reduce(0) { $0 + $1 }\n    return total * (1 + rate)\n"
        #expect(place(of: Self.code, near: range(of: edited, in: edited), in: edited).isOutdated == false)

        let other = "    let sum = basket.worth\n    return sum\n"
        #expect(place(of: Self.code, near: range(of: other, in: other), in: other).isOutdated)
    }

    @Test("Where a longer piece took their place, only those lines of it are meant that have something of them")
    func narrows() {
        let text = """
        guard let first else { return nil }

            let total = items.map(\\.price).reduce(0) { $0 + $1 }
            log(total)
            return total * (1 + rate)
        let other = 3
        }

        """
        let here = place(of: Self.code, near: NSRange(location: 0, length: (text as NSString).length), in: text)
        #expect(!here.isOutdated)
        #expect(here.code.hasSuffix("return total * (1 + rate)\n"))
        #expect(here.code.contains("log(total)"))
        #expect(!here.code.contains("other"))
    }

    @Test("A line typed right under them is not one of them, and a brace of theirs stays one")
    func keepsItsOwn() {
        let code = "if a {\n    b(c)\n}\n"
        let more = "\(code)let d = 1\n"
        #expect(place(of: code, near: range(of: more, in: more), in: more) == (code, false))

        let edited = "if a {\n    b(e)\n}\n"
        #expect(place(of: code, near: range(of: edited, in: edited), in: edited) == (edited, false))
    }

    @Test("Only a part of a line being left of the range, the whole line is meant")
    func takesWholeLines() {
        let text = "a\n    return total * rate\nb\n"
        #expect(place(of: "    return total * rate\n", near: range(of: "total", in: text), in: text) == ("    return total * rate\n", false))
    }

    @Test("Lines that were deleted are outdated, and keep their place")
    func deleted() {
        let text  = "func sum() {\n}\n"
        let place = CommentPlace(of: Self.code, near: NSRange(location: 13, length: 0), in: text as NSString)
        #expect(place == CommentPlace(of: Self.code, near: NSRange(location: 13, length: 0), in: text as NSString))
        #expect(place.isOutdated)
        #expect(place.range == NSRange(location: 13, length: 0))
    }

    @Test("Lines that were put elsewhere are found there, the nearest of several")
    func follows() {
        let text = "\(Self.code)a\nb\nc\nd\n\(Self.code)"
        let near = NSRange(location: (text as NSString).length - Self.code.utf16.count - 2, length: 0)
        let last = CommentPlace(of: Self.code, near: near, in: text as NSString)
        #expect(!last.isOutdated)
        #expect(last.range.upperBound == (text as NSString).length)

        let first = CommentPlace(of: Self.code, near: NSRange(location: Self.code.utf16.count, length: 0), in: text as NSString)
        #expect(first.range == NSRange(location: 0, length: Self.code.utf16.count))
    }

    @Test("A brace or a word or two are not looked for elsewhere", arguments: ["}\n", "return nil\n"])
    func doesNotGuess(code: String) {
        let text = "a\nsomething else in between\n\(code)"
        #expect(CommentPlace(of: code, near: NSRange(location: 0, length: 2), in: text as NSString).isOutdated)
    }

    @Test("However few words they are, lines that were put back are the same ones", arguments: ["}\n", "}\r\n"])
    func comesBack(line: String) {
        let text  = "a\n\(line)b\n\(line)" as NSString
        let place = NSRange(location: 2, length: (line as NSString).length)
        // As it is while they are gone, and once they are back: the place is after them then.
        for location in [place.location, place.upperBound] {
            let found = CommentPlace(of: "}", near: NSRange(location: location, length: 0), in: text)
            #expect(!found.isOutdated)
            #expect(found.range == place)
        }
    }

    @Test("A part of a longer line is not the line")
    func wantsWholeLines() {
        let text = "x\nlet a = b(c) + d\n"
        #expect(CommentPlace(of: "let a = b(c)", near: NSRange(location: 0, length: 0), in: text as NSString).isOutdated)
    }

    @Test("Without words, all of a line has to be there")
    func braces() {
        #expect(!CommentPlace(of: "  }\n", near: NSRange(location: 0, length: 2), in: "}\nb\n").isOutdated)
        #expect(CommentPlace(of: "}\n", near: NSRange(location: 0, length: 3), in: "})\nb\n").isOutdated)
        // An empty line, and the end of a text.
        #expect(!CommentPlace(of: "\n", near: NSRange(location: 2, length: 1), in: "a\n\nb").isOutdated)
        #expect(!CommentPlace(of: "", near: NSRange(location: 2, length: 0), in: "a\n").isOutdated)
    }

    @Test("A place that is not in the text any more is brought into it")
    func staysInside() {
        let place = CommentPlace(of: "gone and away now\n", near: NSRange(location: 90, length: 20), in: "ab\n")
        #expect(place.range == NSRange(location: 3, length: 0))
        #expect(place.isOutdated)
    }

    @Test("Lines are counted as the editor counts them")
    func counts() {
        let lines = TextLines("a\r\nb\n\nc")
        #expect(lines.numbers(of: NSRange(location: 0, length: 0)) == 1...1)
        #expect(lines.numbers(of: NSRange(location: 0, length: 3)) == 1...1)
        #expect(lines.numbers(of: NSRange(location: 0, length: 4)) == 1...2)
        #expect(lines.numbers(of: NSRange(location: 3, length: 4)) == 2...4)
        #expect(lines.numbers(of: NSRange(location: 7, length: 0)) == 4...4)
        #expect(TextLines("a\n").numbers(of: NSRange(location: 2, length: 0)) == 2...2)
        #expect(TextLines("").numbers(of: NSRange(location: 0, length: 0)) == 1...1)

        #expect(lines.characters(of: 1...1) == NSRange(location: 0, length: 3))
        #expect(lines.characters(of: 2...4) == NSRange(location: 3, length: 4))
        #expect(lines.characters(of: 4...9) == NSRange(location: 6, length: 1))
        #expect(lines.characters(of: 8...9) == NSRange(location: 7, length: 0))
        #expect(TextLines("").characters(of: 1...3) == NSRange(location: 0, length: 0))
    }
}
