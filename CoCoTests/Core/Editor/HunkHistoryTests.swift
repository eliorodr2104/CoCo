import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Hunk history")
struct HunkHistoryTests {

    /// A text and what is known of it, as a document keeps them.
    private struct Page {

        let text    = NSMutableString()
        var history = HunkHistory()
        /// When others write next.
        var date    = Date(timeIntervalSince1970: 0)

        init(_ lines: [String]) { text.setString(lines.joined()) }

        var lines: [String] { (text as String).split(separator: "\n").map { "\($0)\n" } }

        private func put(_ edits: [TextEdit]) {
            for edit in edits.reversed() { text.replaceCharacters(in: edit.range, with: edit.text) }
        }

        mutating func write(_ lines: [String]) {
            let merge = LineMerge(base: text as String, local: text as String, external: lines.joined())
            _ = history.add(merge.hunks.map { ($0.localRange, $0.before, $0.after) }, by: nil, at: date)
            put(merge.hunks.map { TextEdit(range: $0.localRange, text: $0.after) })
        }

        mutating func type(_ words: String, over range: NSRange) {
            text.replaceCharacters(in: range, with: words)
            let length = (words as NSString).length
            history.follow(over: NSRange(location: range.location, length: length), by: length - range.length, in: text)
        }

        mutating func undo(_ hunk: EditorHunk) {
            let inverse = HunkInverse(of: hunk, in: text as String)
            history.undo(hunk, by: inverse)
            put(inverse.edits)
        }

        /// What can be taken back, as it is in the text.
        var shown: [String] { history.topmost.map { text.substring(with: $0.range) } }
    }

    private static let dozen = (0..<12).map { "line \($0)\n" }

    @Test("However often an agent wrote over its own lines, all of it taken back in any order is the text from before", arguments: [false, true])
    func takesBackAnyOrder(isTyping: Bool) {
        var chance = SeededGenerator(seed: 31)
        var undone = 0
        for round in 0..<3_000 {
            var page = Page(Self.dozen)
            for turn in 0..<4 {
                var lines = page.lines
                for index in 0..<Int.random(in: 1...3, using: &chance) {
                    let place  = Int.random(in: 0..<lines.count, using: &chance)
                    let length = min(Int.random(in: 0...3, using: &chance), lines.count - place - 1)
                    let new    = (0..<Int.random(in: 0...2, using: &chance)).map { "theirs \(turn) \(index) \($0)\n" }
                    lines.replaceSubrange(place..<(place + length), with: new)
                }
                page.write(lines)
                #expect(page.lines == lines, "round \(round)")
                guard isTyping else { continue }

                let place = page.text.lineRange(for: NSRange(location: Int.random(in: 0...page.text.length, using: &chance), length: 0))
                page.type("typed \(turn)\n", over: NSRange(location: place.location, length: 0))
            }
            while let hunk = page.history.topmost.randomElement(using: &chance) {
                page.undo(hunk)
                undone += 1
            }
            #expect(page.lines.filter { !$0.hasPrefix("typed") } == Self.dozen && page.history.hunks.isEmpty, "round \(round)")
        }
        #expect(undone > 10_000)
    }

    @Test("Of a change whose two ends were cut off one after the other, each end comes back by itself")
    func keepsBothEnds() throws {
        var page = Page(["one\n", "two\n", "three\n"])
        page.write(["one\n", "a\n", "b\n", "c\n", "three\n"])
        page.write(["one\n", "a\n", "b\n"])
        page.write(["b\n"])
        #expect(page.shown == ["", ""])

        // The first of them is taken back while the other is still there, and then the whole change is one again.
        page.undo(try #require(page.history.topmost.first))
        #expect(page.text as String == "b\nc\nthree\n" && page.shown == [""])
        page.undo(try #require(page.history.topmost.first))
        #expect(page.text as String == "one\na\nb\nc\nthree\n" && page.shown == ["a\nb\nc\n"])
        page.undo(try #require(page.history.topmost.first))
        #expect(page.text as String == "one\ntwo\nthree\n" && page.history.hunks.isEmpty)
    }

    @Test("⌘Z over what an agent wrote is the same as taking that back")
    func followsUndo() {
        var page = Page(["one\n", "two\n", "three\n"])
        page.write(["one\n", "three\n"])
        page.write(["one\n", "THREE\n"])
        #expect(page.shown == ["", "THREE\n"])

        page.type("three\n", over: NSRange(location: 4, length: 6))
        #expect(page.shown == [""] && page.history.hunks.map(\.before) == ["two\n"])
        page.type("two\n", over: NSRange(location: 4, length: 0))
        #expect(page.history.hunks.isEmpty)
    }

    @Test("Thousands of changes at once are as quick as the few that are kept of them")
    func keepsUpWithMany() {
        let lines = (0..<20_000).map { "line \($0)\n" }
        var page  = Page(lines)
        page.write(["first\n"] + lines)
        let merge = LineMerge(
            base    : page.text as String,
            local   : page.text as String,
            external: "first\n" + lines.enumerated().map { $0.isMultiple(of: 2) ? "theirs \($0)\n" : $1 }.joined()
        )
        let began = ContinuousClock.now
        _ = page.history.add(merge.hunks.map { ($0.localRange, $0.before, $0.after) }, by: nil, at: page.date)
        #expect(ContinuousClock.now - began < .milliseconds(250))
        #expect(merge.hunks.count == 10_000 && page.history.hunks.count == 64)
        #expect(page.history.hunks.map(\.range) == merge.hunks.suffix(64).map(\.mergedRange))
    }
}
