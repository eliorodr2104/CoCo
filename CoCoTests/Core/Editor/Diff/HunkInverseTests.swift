import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Hunk inverse")
struct HunkInverseTests {

    /// Takes back what took the place of `before`, whose first character is at `place` by now.
    private func undone(
        _ before : String,
        _ after  : String,
        at place : Int,
        length   : Int? = nil,
        in text  : String
    ) -> String {
        let hunk = EditorHunk(
            id       : UUID(),
            provider : nil,
            range    : NSRange(location: place, length: length ?? (after as NSString).length),
            before   : before,
            after    : after,
            appliedAt: Date()
        )
        return Self.edited(text, HunkInverse(of: hunk, in: text).edits)
    }

    private static func edited(_ text: String, _ edits: [TextEdit]) -> String {
        let text = NSMutableString(string: text)
        for edit in edits.reversed() { text.replaceCharacters(in: edit.range, with: edit.text) }
        return text as String
    }

    @Test("Lines that were changed, added or deleted are as they were, and no other is touched")
    func takesBack() {
        #expect(undone("two\n", "TWO\nand\n", at: 4, in: "one\nTWO\nand\nthree\n") == "one\ntwo\nthree\n")
        #expect(undone("", "new\n", at: 4, in: "one\nnew\ntwo\n") == "one\ntwo\n")
        #expect(undone("two\n", "", at: 4, in: "one\nthree\n") == "one\ntwo\nthree\n")
        // In lines that end in another way too.
        #expect(undone("two\r\n", "TWO\r\n", at: 5, in: "one\r\nTWO\r\nthree\r\n") == "one\r\ntwo\r\nthree\r\n")
    }

    @Test("The last line may have had no break after it")
    func endsAsBefore() {
        #expect(undone("two", "two\nthree\n", at: 4, in: "one\ntwo\nthree\n") == "one\ntwo")
        #expect(undone("three", "", at: 8, in: "one\ntwo\n") == "one\ntwo\nthree")
        // It has others under it by now, or before it.
        #expect(undone("two", "two\nthree\n", at: 4, in: "one\ntwo\nthree\nmine\n") == "one\ntwo\nmine\n")
        #expect(undone("three\n", "", at: 7, in: "one\ntwo") == "one\ntwo\nthree\n")
    }

    @Test("What the person typed beside them stays, and what they typed over them goes")
    func keepsTheRest() {
        // Before the first character, on the same line.
        #expect(undone("two\n", "TWO\n", at: 6, in: "one\n- TWO\nthree\n") == "one\n- two\nthree\n")
        #expect(undone("a\nb\nc\n", "A\nb\nC\n", at: 0, length: 9, in: "A\nmine\nC\n") == "a\nmine\nc\n")
        #expect(undone("a\nb\n", "A\nB\n", at: 0, length: 9, in: "A\nB mine\n") == "a\nb\n")
    }

    @Test("There is nothing to do where it is as before, or where the text ends before")
    func doesNothing() {
        #expect(undone("two\n", "TWO\n", at: 4, in: "one\ntwo\n") == "one\ntwo\n")
        #expect(undone("two\n", "TWO\n", at: 40, in: "one\n") == "one\n")
    }

    /// Lines of a text with some of them changed, gone, or put between.
    private func edited(_ lines: [String], _ mark: String, _ chance: inout SeededGenerator) -> [String] {
        lines.enumerated().flatMap { index, line in
            switch Int.random(in: 0..<9, using: &chance) {
            case 0 : [String]()
            case 1 : ["\(mark) \(index)\n"]
            case 2 : [line, "\(mark) \(index)\n", "\(mark) \(index) again\n"]
            default: [line]
            }
        }
    }

    @Test("Whatever both sides wrote, taking back each of the others' changes in any order leaves the person's text")
    func leavesTheOwnText() {
        var chance = SeededGenerator(seed: 21)
        var undone = 0
        for round in 0..<3_000 {
            let base  = (0..<Int.random(in: 1...14, using: &chance)).map { "line \($0)\n" }
            let mine  = edited(base, "mine", &chance).joined()
            let merge = LineMerge(base: base.joined(), local: mine, external: edited(base, "theirs", &chance).joined())
            var text  = merge.text
            var hunks = merge.hunks.map {
                EditorHunk(id: UUID(), provider: nil, range: $0.mergedRange, before: $0.before, after: $0.after, appliedAt: Date())
            }
            // Which of two deletions at one place was the first is known to the document alone.
            guard Set(hunks.map(\.range)).count == hunks.count else { continue }

            while let index = hunks.indices.randomElement(using: &chance) {
                let hunk  = hunks.remove(at: index)
                let edits = HunkInverse(of: hunk, in: text).edits
                #expect(zip(edits, edits.dropFirst()).allSatisfy { $0.range.upperBound <= $1.range.location }, "round \(round)")
                text = Self.edited(text, edits)
                for index in hunks.indices { hunks[index].range = hunks[index].range.moved(over: edits) }
                // The others are where they were.
                for other in hunks { #expect((text as NSString).substring(with: other.range) == other.after, "round \(round)") }
                undone += 1
            }
            #expect(text == mine, "round \(round)")
        }
        #expect(undone > 3_000)
    }
}
