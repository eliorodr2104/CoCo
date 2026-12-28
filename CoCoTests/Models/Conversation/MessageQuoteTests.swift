import Foundation
import Testing
@testable import CoCo

@Suite("Saved quotes")
nonisolated struct MessageQuoteTests {

    private static let messageID = "5F0C1B1E-3C39-4B0B-8C42-0F5B7C1D2E3F"
    private static let quote     = #"{"messageID":"\#(messageID)","text":"Old words"}"#

    private func check(_ quotes: [MessageQuote]) throws {
        let quote = try #require(quotes.first)
        #expect(quotes.count == 1)
        #expect(quote.text == "Old words")
        #expect(quote.note == nil)
        #expect(quote.isFromPerson)
        #expect(quote.id == UUID(uuidString: Self.messageID))
    }

    private func again<Value: Codable>(_ value: Value) throws -> Value {
        try JSONDecoder().decode(Value.self, from: JSONEncoder().encode(value))
    }

    @Test("A draft and a queued message saved with one quote open with it, and are saved with several")
    func opensOldDrafts() throws {
        let queued = #"{"id":"\#(UUID())","text":"q","attachments":[],"quote":\#(Self.quote)}"#
        let json   = #"{"text":"t","attachments":[],"quote":\#(Self.quote),"queue":[\#(queued)],"waitingSteered":[\#(queued)]}"#
        var draft  = try JSONDecoder().decode(ThreadDraft.self, from: Data(json.utf8))
        try check(draft.quotes)
        try check(try #require(draft.queue?.first).quotes)
        try check(try #require(draft.waitingSteered?.first).quotes)

        draft.quotes.append(MessageQuote(messageID: UUID(), authorID: UUID(), text: "New", note: " note\n"))
        let saved = try again(draft)
        #expect(saved == draft)
        #expect(saved.quotes.map(\.note) == [nil, "note"])
    }

    @Test("A message saved with one quote, or with none, opens as it was")
    func opensOldMessages() throws {
        func record(_ quote: String) throws -> PersistedConversationSnapshot.MessageRecord {
            let json = #"{"id":"\#(UUID())","conversationID":"\#(UUID())","text":"m","createdAt":1,"sequence":4,"delivery":"completed","attachments":[],"isSteered":true\#(quote)}"#
            return try JSONDecoder().decode(PersistedConversationSnapshot.MessageRecord.self, from: Data(json.utf8))
        }
        let old = try record(#","quote":\#(Self.quote)"#)
        try check(old.quotes)
        try check(old.snapshot.quotes)
        #expect(old.isSteered)
        #expect(try again(old) == old)
        #expect(try record("").quotes.isEmpty)
    }

    @Test("A comment on code is saved with where it is")
    func savesComments() throws {
        let anchor = CodeAnchor(path: "Sources/App/Main.swift", lines: 12...14, baseHash: "abc", isOutdated: true)
        let quote  = MessageQuote(id: UUID(), on: "let a = 1", at: anchor, note: "Why?")
        #expect(try again(quote) == quote)
        #expect(quote.anchor == anchor)
        #expect(quote.isFromPerson && !quote.isBlock && !quote.isFailure)
        #expect(!quote.isSame(as: MessageQuote(id: UUID(), on: "let a = 1", at: anchor, note: "Why?")))

        #expect(anchor.shortPath == "App/Main.swift")
        #expect(anchor.name == "Main.swift")
        #expect(anchor.span == "12–14")
        #expect(anchor.words == "lines 12-14")
        #expect(CodeAnchor(path: "a", lines: 3...3, baseHash: "").span == "3")
        #expect(CodeAnchor(path: "a", lines: 3...3, baseHash: "").words == "line 3")
    }

    @Test("A blank note is no note")
    func dropsBlankNotes() {
        let quote = MessageQuote(messageID: UUID(), authorID: nil, text: "a", note: " \n")
        #expect(quote.note == nil)
        #expect(quote.with(note: "x").note == "x")
        #expect(quote.with(note: "x").id == quote.id)
        #expect(![quote].hasNotes)
    }
}
