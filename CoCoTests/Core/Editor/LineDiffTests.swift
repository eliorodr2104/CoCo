import Foundation
import Testing
@testable import CoCo

@Suite("Line diff")
struct LineDiffTests {

    nonisolated private static let one   = "    func one() {\n        1\n    }\n"
    nonisolated private static let two   = "    /// Two.\n    func two() {\n        2\n    }\n"
    nonisolated private static let three = "    func three() {\n        3\n    }\n"

    /// What was added to a text, where that is all that was done to it.
    private func added(to old: String, in new: String) -> [String] {
        let lines = TextLines(new)
        return LineDiff.changes(from: TextLines(old), to: lines).map { lines.text(of: $0.new) }
    }

    // MARK: Where they begin

    @Test("Something new is all of it, and not the end of what is over it", arguments: [
        // Between two others, with what sets it apart from the next one.
        ("struct A {\n\n\(one)\n\(three)}\n", "struct A {\n\n\(one)\n\(two)\n\(three)}\n", "\(two)\n"),
        ("struct A {\n\n\(three)}\n", "struct A {\n\n\(two)\n\(three)}\n", "\(two)\n"),
        // At the end, with what sets it apart from the last one.
        ("struct A {\n\n\(one)}\n", "struct A {\n\n\(one)\n\(two)}\n", "\n\(two)"),
        // With nothing between them.
        ("{\n\(one)\(three)}\n", "{\n\(one)\(two)\(three)}\n", two),
        ("[\n  {\n    1\n  },\n  {\n    3\n  }\n]\n", "[\n  {\n    1\n  },\n  {\n    2\n  },\n  {\n    3\n  }\n]\n", "  {\n    2\n  },\n"),
        ("One.\n\nThree.\n", "One.\n\nTwo.\n\nThree.\n", "Two.\n\n"),
        ("def one():\n\t1\n\ndef three():\n\t3\n", "def one():\n\t1\n\ndef two():\n\t2\n\ndef three():\n\t3\n", "def two():\n\t2\n\n"),
        // Of lines that are all the same it is the last.
        ("a\na\nb\n", "a\na\na\nb\n", "a\n"),
    ])
    func begins(old: String, new: String, whole: String) {
        #expect(added(to: old, in: new) == [whole])
        // The same lines are the ones taken away on the way back.
        let lines = TextLines(new)
        #expect(LineDiff.changes(from: lines, to: TextLines(old)).map { lines.text(of: $0.old) } == [whole])
    }

    @Test("It is so beside other changes too, and never goes into them")
    func beside() {
        let old = "struct A {\n\n\(Self.one)\n\(Self.three)}\n"
        let new = "struct B {\n\n\(Self.one)\n\(Self.two)\n\(Self.three.replacing("3", with: "4"))}\n"
        #expect(added(to: old, in: new) == ["struct B {\n", "\(Self.two)\n", "        4\n"])
    }

    @Test("Wherever they are put, they make one text of the other, with a line that stayed between each two", arguments: 0..<8)
    func holds(seed: UInt64) {
        var random = SeededGenerator(seed: seed)
        let some   = ["\n", "    }\n", "    f {\n", "        1\n", "}\n"]
        for _ in 0..<400 {
            var lines = (0..<Int.random(in: 0...14, using: &random)).map { _ in some.randomElement(using: &random)! }
            let old   = TextLines(lines.joined())
            for _ in 0..<Int.random(in: 1...3, using: &random) {
                let start = Int.random(in: 0...lines.count, using: &random)
                let end   = Int.random(in: start...min(start + 3, lines.count), using: &random)
                lines.replaceSubrange(start..<end, with: (0..<Int.random(in: 0...4, using: &random)).map { _ in some.randomElement(using: &random)! })
            }
            let new     = TextLines(lines.joined())
            let changes = LineDiff.changes(from: old, to: new)
            var text    = ""
            var place   = 0
            for change in changes {
                #expect(place == 0 || change.old.lowerBound > place)
                text += old.text(of: place..<change.old.lowerBound) + new.text(of: change.new)
                place = change.old.upperBound
            }
            #expect(text + old.text(of: place..<old.count) == lines.joined())
        }
    }
}
