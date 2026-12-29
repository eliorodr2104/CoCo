import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Line merge")
struct LineMergeTests {

    private static let base = "one\ntwo\nthree\nfour\nfive\n"

    @Test("What each side changed on lines of its own is kept, and the other's lines are told as hunks")
    func mergesDifferentLines() throws {
        let merge = LineMerge(
            base    : Self.base,
            local   : "one\nTWO\nthree\nfour\nfive\n",
            external: "zero\none\ntwo\nthree\nfour\nFIVE\n"
        )

        #expect(merge.text == "zero\none\nTWO\nthree\nfour\nFIVE\n")
        #expect(merge.conflicts.isEmpty)
        // From now on both sides are told from what is on disk.
        #expect(merge.base == "zero\none\ntwo\nthree\nfour\nFIVE\n")

        let first = try #require(merge.hunks.first)
        #expect(merge.hunks.count == 2)
        #expect(first.localLines == 0..<0)
        #expect(first.mergedLines == 0..<1)
        #expect(first.before == "")
        #expect(first.after == "zero\n")
        #expect(first.lineDelta == 1)
        let second = merge.hunks[1]
        #expect(second.localLines == 4..<5)
        #expect(second.mergedLines == 5..<6)
        #expect(second.before == "five\n")
        #expect((merge.text as NSString).substring(with: second.mergedRange) == "FIVE\n")
    }

    @Test("Lines next to each other are different lines")
    func mergesNeighbours() {
        let merge = LineMerge(base: Self.base, local: "one\nTWO\nthree\nfour\nfive\n", external: "one\ntwo\nTHREE\nfour\nfive\n")

        #expect(merge.text == "one\nTWO\nTHREE\nfour\nfive\n")
        #expect(merge.conflicts.isEmpty)
    }

    @Test("Of two stretches that run into each other, only the lines both changed are in conflict")
    func splitsOverlaps() {
        let merge = LineMerge(
            base    : Self.base,
            local   : "ONE\nTWO\nmine\nfour\nfive\n",
            external: "one\ntwo\ntheirs\nFOUR\nFIVE\n"
        )

        #expect(merge.text == "ONE\nTWO\nmine\nFOUR\nFIVE\n")
        #expect(merge.conflicts.map(\.mergedLines) == [2..<3])
        #expect(merge.conflicts.map(\.common) == ["three\n"])
        #expect(merge.conflicts.map(\.external) == ["theirs\n"])
        #expect(merge.hunks.map(\.mergedLines) == [3..<5])
        #expect(merge.base == "one\ntwo\nthree\nFOUR\nFIVE\n")
    }

    @Test("Lines both sides changed keep the local text, and nothing of the other side is lost")
    func tellsConflicts() throws {
        let merge = LineMerge(
            base    : Self.base,
            local   : "one\ntwo\nmine\nfour\nfive\n",
            external: "one\ntwo\ntheirs\nfour\nFIVE\n"
        )

        #expect(merge.text == "one\ntwo\nmine\nfour\nFIVE\n")
        let conflict = try #require(merge.conflicts.first)
        #expect(merge.conflicts.count == 1)
        #expect(conflict.mergedLines == 2..<3)
        #expect(conflict.common == "three\n")
        #expect(conflict.local == "mine\n")
        #expect(conflict.external == "theirs\n")
        #expect((merge.text as NSString).substring(with: conflict.mergedRange) == "mine\n")

        // Until somebody decides, it stays a conflict however often it is looked at.
        let again = LineMerge(base: merge.base, local: merge.text, external: "one\ntwo\ntheirs\nfour\nFIVE\n")
        #expect(again.text == merge.text)
        #expect(again.hunks.isEmpty)
        #expect(again.conflicts.map(\.external) == ["theirs\n"])
    }

    @Test("The same change on both sides is one change")
    func takesTheSameOnce() {
        let changed = "one\ntwo\n3\nfour\nfive\n"
        let merge   = LineMerge(base: Self.base, local: changed, external: changed)

        #expect(merge.text == changed)
        #expect(merge.hunks.isEmpty)
        #expect(merge.conflicts.isEmpty)
    }

    @Test("Two different texts put in the same place are for the person to put in order")
    func insertionsAtOnePlaceConflict() {
        let merge = LineMerge(base: "a\nb\n", local: "a\nmine\nb\n", external: "a\ntheirs\nb\n")

        #expect(merge.conflicts.map(\.local) == ["mine\n"])
        #expect(merge.conflicts.map(\.external) == ["theirs\n"])
        #expect(merge.conflicts.map(\.common) == [""])
    }

    @Test("Nothing is put behind a last line that lost its break")
    func respectsAnOpenEnd() {
        let merge = LineMerge(base: "a\nb\n", local: "a\nb", external: "a\nb\nc\n")

        #expect(!merge.text.contains("bc"))
        #expect(merge.conflicts.count == 1)
    }

    @Test("Line breaks and letters are compared as they are written", arguments: [
        ("a\r\nb\r\n", "a\r\nB\r\n", "A\r\nb\r\n", "A\r\nB\r\n"),
        ("a\rb\r", "a\rB\r", "A\rb\r", "A\rB\r"),
        // One is a single character, the other a letter and an accent.
        ("caf\u{E9}\nb\n", "caf\u{E9}\nB\n", "cafe\u{301}\nb\n", "cafe\u{301}\nB\n"),
        ("👩‍👩‍👧\nb\n", "👩‍👩‍👧\nB\n", "👩‍👩‍👧 🎉\nb\n", "👩‍👩‍👧 🎉\nB\n"),
    ])
    func keepsUnits(base: String, local: String, external: String, merged: String) {
        let merge = LineMerge(base: base, local: local, external: external)

        #expect(Array(merge.text.utf16) == Array(merged.utf16))
        #expect(merge.conflicts.isEmpty)
    }

    /// Edits of both sides at random. Each line that is added is written once in all, so none can be mistaken for another.
    @Test("Whatever both sides do, no line is lost and none is doubled")
    func losesNothing() {
        var generator = SeededGenerator(seed: 7)
        var written   = 0

        func edited(_ lines: [String], _ mark: String) -> String {
            var lines = lines
            for _ in 0..<Int.random(in: 0...5, using: &generator) {
                let place = Int.random(in: 0...lines.count, using: &generator)
                written += 1
                switch Int.random(in: 0..<3, using: &generator) {
                case 0                          : lines.insert("\(mark)\(written)\n", at: place)
                case 1 where place < lines.count: lines.remove(at: place)
                case 2 where place < lines.count: lines[place] = "\(mark)\(written)\n"
                default                         : break
                }
            }
            return lines.joined()
        }
        func count(_ text: String, _ sign: Int, in tally: inout [Substring: Int]) {
            for line in text.split(separator: "\n") { tally[line, default: 0] += sign }
        }

        for round in 0..<5_000 {
            // Few different lines, so they are easy to take for each other.
            let lines    = (0..<Int.random(in: 0...16, using: &generator)).map { _ in "l\(Int.random(in: 0..<6, using: &generator))\n" }
            let base     = lines.joined()
            let local    = edited(lines, "mine")
            let external = edited(lines, "theirs")
            let merge    = LineMerge(base: base, local: local, external: external)

            var tally: [Substring: Int] = [:]
            count(merge.text, 1, in: &tally)
            for conflict in merge.conflicts {
                count(conflict.external, 1, in: &tally)
                count(conflict.common, -1, in: &tally)
            }
            count(local, -1, in: &tally)
            count(external, -1, in: &tally)
            count(base, 1, in: &tally)
            // Only what both took away is left over: it was taken away once.
            #expect(tally.allSatisfy { $0.value == 0 || $0.value > 0 && $0.key.hasPrefix("l") }, "round \(round)")

            let rebuilt = NSMutableString(string: local)
            for hunk in merge.hunks.reversed() { rebuilt.replaceCharacters(in: hunk.localRange, with: hunk.after) }
            #expect(rebuilt as String == merge.text, "round \(round)")

            // What is told from is the other side's text, but for the lines in conflict, which are where they are said to be.
            let settled = NSMutableString(string: merge.base)
            for conflict in merge.conflicts.reversed() {
                #expect(settled.substring(with: conflict.baseRange) == conflict.common, "round \(round)")
                settled.replaceCharacters(in: conflict.baseRange, with: conflict.external)
            }
            #expect(settled as String == external, "round \(round)")

            let mirrored = LineMerge(base: base, local: external, external: local)
            #expect(mirrored.conflicts.count == merge.conflicts.count, "round \(round)")
            if merge.conflicts.isEmpty { #expect(mirrored.text == merge.text, "round \(round)") }
        }
    }

    @Test("A range stays on its characters as the text around it is edited", arguments: [
        // Typed before it, right before it, in it, right after it.
        (NSRange(location: 2, length: 3), 3, NSRange(location: 13, length: 5)),
        (NSRange(location: 10, length: 3), 3, NSRange(location: 13, length: 5)),
        (NSRange(location: 12, length: 3), 3, NSRange(location: 10, length: 8)),
        (NSRange(location: 15, length: 3), 3, NSRange(location: 10, length: 5)),
        // Its first characters, its last ones and all of it replaced by one.
        (NSRange(location: 8, length: 1), -3, NSRange(location: 8, length: 4)),
        (NSRange(location: 13, length: 1), -3, NSRange(location: 10, length: 4)),
        (NSRange(location: 8, length: 1), -9, NSRange(location: 8, length: 1)),
    ])
    func movesRanges(edited: NSRange, delta: Int, expected: NSRange) {
        #expect(NSRange(location: 10, length: 5).moved(over: edited, by: delta) == expected)
    }

    @Test("A selection stays in its line as others write that anew, on its words where they still are", arguments: [
        // Before what is other in the line, after it, and at the end.
        ("let| total = a + b\n", "let| total: Int = a + b\n"),
        ("let total = a| + b\n", "let total: Int = a| + b\n"),
        ("let total = a + b|\n", "let total: Int = a + b|\n"),
        // Within it.
        ("let co|unt = 1\n", "let nu|mber = 1\n"),
        ("let sto|rage = 1\n", "let a| = 1\n"),
        ("let ab|c = 1\n", "let 🚀|🚀 = 1\n"),
        ("let a|bc = 1\n", "let |🚀🚀 = 1\n"),
        ("let ‹to›tal = 1\n", "let ‹am›ount = 1\n"),
        // All of the lines moved in, two of them gone, more of them come, and none left.
        ("if a {\nb|c()\n}\n", "    if a {\n        b|c()\n    }\n"),
        ("‹if a {\nbc›()\n}\n", "‹    if a {\n        bc›()\n    }\n"),
        ("one\ntwo\nth|ree\n", "1|\n"),
        ("on|e\n", "si|x\ntwo\none\n"),
        ("‹on›e\n", "|"),
    ])
    func movesSelections(before: String, after: String) {
        // The same lines between others, so it is seen to be counted from where they begin.
        let page = MarkedPage("first\n" + before + "last\n")
        let edit = TextEdit(
            range: NSRange(location: 6, length: (page.text as NSString).length - 11),
            text : MarkedPage(after).text
        )
        let over = TextEdit(range: NSRange(location: 0, length: 0), text: "🚀\n")
        #expect(page.after([over, edit]) == MarkedPage("🚀\nfirst\n" + after + "last\n"))
    }
}
