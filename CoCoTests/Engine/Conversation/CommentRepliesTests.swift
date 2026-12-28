import Foundation
import Testing
@testable import CoCo

@Suite("Answers to comments on code")
nonisolated struct CommentRepliesTests {

    private static let first  = id("3f9a")
    private static let second = id("77b0")
    private static let third  = id("c01d")
    private static let marks  = ["3f9a": first, "77b0": second, "c01d": third]

    private static func id(_ mark: String) -> UUID {
        UUID(uuidString: "\(mark)0000-0000-4000-8000-000000000000") ?? UUID()
    }

    private static func comment(_ id: UUID) -> MessageQuote {
        MessageQuote(
            id  : id,
            on  : "let a = 1",
            at  : CodeAnchor(path: "Sources/App.swift", lines: 1...1, baseHash: ""),
            note: "Why?"
        )
    }

    private func said(_ text: String, goesOn: Bool = false) -> [UUID: String] {
        CommentReplies.parts(of: text, marks: Self.marks, goesOn: goesOn).said
    }

    // MARK: Marks

    @Test("Marks are the starts of the ids, as long as it takes for them to differ")
    func marksDiffer() throws {
        let twins = try ["3f9a1200", "3f9a1300", "aaaa0000"].map {
            try #require(UUID(uuidString: "\($0)-0000-4000-8000-000000000000"))
        }
        #expect(CommentMark.marks(of: twins).values.sorted() == ["3f9a12", "3f9a13", "aaaa00"])
        #expect(CommentMark.marks(of: [Self.first, Self.second]).values.sorted() == ["3f9a", "77b0"])
        #expect(CommentMark.marks(of: [Self.first, Self.first]).count == 1)
    }

    @Test("Only several comments are marked, and passages never are")
    func marksOnlySeveral() {
        let passage = MessageQuote(messageID: UUID(), authorID: nil, text: "words")
        #expect(CommentMark.marks(of: [Self.comment(Self.first), passage]).isEmpty)
        #expect(CommentMark.marks(of: [Self.comment(Self.first), passage, Self.comment(Self.second)]) == [Self.first: "3f9a", Self.second: "77b0"])
    }

    // MARK: Reading

    @Test("What follows a mark is about its comment, up to the next mark")
    func cuts() {
        let parts = CommentReplies.parts(
            of   : "I looked at both.\n\n[#3f9a] It is nil.\n\nMore on that.\n\n[#77b0] Renamed.\n",
            marks: Self.marks
        )
        #expect(parts.lead == "I looked at both.")
        #expect(parts.said == [Self.first: "It is nil.\n\nMore on that.", Self.second: "Renamed."])
    }

    @Test("However a mark is dressed up, only the words are left", arguments: [
        ("[#3f9a] Words", "Words"),
        ("[#3F9A]: Words", "Words"),
        ("[3f9a] Words", "Words"),
        ("[#3f9a] - Words", "Words"),
        ("[#3f9a] — Words", "Words"),
        ("**[#3f9a]** Words", "Words"),
        ("**[#3f9a]:** Words", "Words"),
        ("**[#3f9a]**: Words", "Words"),
        ("`[#3f9a]` Words", "Words"),
        ("**[#3f9a] Main.swift:** Words", "**Main.swift:** Words"),
        ("### [#3f9a] Words", "Words"),
        ("### [#3f9a]\nWords", "Words"),
        ("### **[#3f9a]**\n\nWords", "Words"),
        ("- [#3f9a] Words", "Words"),
        ("* **[#3f9a]** Words", "Words"),
        ("1. [#3f9a] Words", "Words"),
        ("> [#3f9a] Words", "Words"),
        ("[#3f9a] -1 is right", "-1 is right"),
        ("[#3f9a] `nil` is right", "`nil` is right"),
        ("[#3f9a]", ""),
    ])
    func undresses(text: String, words: String) {
        #expect(said(text) == [Self.first: words])
    }

    @Test("One answer can be to several comments", arguments: [
        "[#3f9a] [#77b0] Both", "[#3f9a], [#77b0]: Both", "[#3f9a, #77b0] Both", "[#3f9a] and [#77b0] Both", "**[#3f9a] & [#77b0]** Both",
        "[#3f9a]/[#77b0] Both",
    ])
    func answersSeveral(text: String) {
        #expect(said(text) == [Self.first: "Both", Self.second: "Both"])
    }

    @Test("A mark in the middle of a line, an unknown one and one in code begin nothing", arguments: [
        "As in [#3f9a], fine", "[#beef] Words", "[link](https://a.b)", "```\n[#3f9a] Words\n```", "[ ] a task", "[]", "[#3f9a, #beef] Words",
    ])
    func ignores(text: String) {
        let parts = CommentReplies.parts(of: text, marks: Self.marks)
        #expect(parts.said.isEmpty)
        #expect(parts.lead == text)
    }

    @Test("It can come back to a comment, and code in an answer stays whole")
    func comesBack() {
        #expect(said("[#3f9a] One\n[#77b0] Two\n```swift\n# [#3f9a]\n[#3f9a]\n```\n[#3f9a] Three") == [
            Self.first : "One\n\nThree",
            Self.second: "Two\n```swift\n# [#3f9a]\n[#3f9a]\n```",
        ])
    }

    @Test("A rule or a heading before the next mark is not a part of the answer")
    func dropsBreaks() {
        #expect(said("[#3f9a] One\n\n---\n\n[#77b0] Two\n\n### Next\n[#c01d] Three\n***") == [
            Self.first: "One", Self.second: "Two", Self.third: "Three",
        ])
    }

    // MARK: As it comes

    @Test("At no point of an answer is half a mark shown, nor words of one comment under another")
    func readsAsItComes() {
        let text  = "Looking.\n\n**[#3f9a]** The first.\n\n- [#77b0]: The *second*, [see](x).\n\n[#c01d] The third.\n"
        let whole = said(text)
        var seen  : [UUID: Int] = [:]
        for end in text.indices {
            for (id, words) in said(String(text[...end]), goesOn: true) {
                #expect(!words.contains("[#") && !words.hasSuffix("**"), "\(words)")
                #expect(whole[id]?.hasPrefix(words) == true, "\(words)")
                // It only ever grows.
                #expect(words.count >= seen[id] ?? 0)
                seen[id] = words.count
            }
        }
        #expect(whole == [Self.first: "The first.", Self.second: "The *second*, [see](x).", Self.third: "The third."])
    }

    @Test("A comment that went alone has all of the answer, message by message")
    func answersOne() {
        var replies = CommentReplies()
        replies.listen(for: [Self.comment(Self.first)])
        #expect(replies.reply(to: Self.first) == nil)

        let (one, two) = (UUID(), UUID())
        replies.hear("I will", in: one, goesOn: true)
        replies.hear("I will look.\n", in: one, goesOn: false)
        replies.hear("It is nil.", in: two, goesOn: true)
        #expect(replies.reply(to: Self.first) == "I will look.\n\nIt is nil.")
        #expect(replies.message(for: Self.first) == one)
    }

    @Test("Without any mark nobody can tell, and nothing is taken for an answer to one of several")
    func fallsBack() {
        var replies = CommentReplies()
        replies.listen(for: [Self.comment(Self.first), Self.comment(Self.second)])
        replies.hear("Both are fine.", in: UUID(), goesOn: false)
        #expect(replies.ids == [Self.first, Self.second])
        #expect(replies.reply(to: Self.first) == nil)
        #expect(replies.message(for: Self.second) == nil)
    }

    @Test("Each of several has its words of every message")
    func answersInMessages() {
        var replies = CommentReplies()
        replies.listen(for: [Self.comment(Self.first), Self.comment(Self.second)])
        let (one, two) = (UUID(), UUID())
        replies.hear("On it.\n[#77b0] Reading.", in: one, goesOn: false)
        replies.hear("Done.\n[#3f9a] Yes.\n[#77b0] No.", in: two, goesOn: false)
        #expect(replies.reply(to: Self.first) == "Yes.")
        #expect(replies.reply(to: Self.second) == "Reading.\n\nNo.")
        #expect(replies.message(for: Self.first) == two)
        #expect(replies.message(for: Self.second) == one)
    }

    @Test("A comment that joins a turn hears what begins after it")
    func joins() {
        var replies = CommentReplies()
        replies.listen(for: [])
        replies.hear("Before.", in: UUID(), goesOn: false)
        let running = UUID()
        replies.hear("In the middle", in: running, goesOn: true)
        replies.listen(for: [Self.comment(Self.first)])
        replies.hear("In the middle of it.", in: running, goesOn: false)
        #expect(replies.reply(to: Self.first) == nil)

        replies.hear("After.", in: UUID(), goesOn: false)
        #expect(replies.reply(to: Self.first) == "After.")
    }

    @Test("Reading a long answer costs little at each step")
    func readsFast() {
        let text  = String(repeating: "Some words of an answer that goes on, `code` and all.\n", count: 200) + "[#3f9a] " + String(repeating: "More of them, one line after the other.\n", count: 500)
        let clock = ContinuousClock()
        let spent = clock.measure { for _ in 0..<20 { _ = said(text, goesOn: true) } } / 20
        #expect(spent < .milliseconds(20), "\(text.utf8.count) bytes in \(spent)")
    }
}
