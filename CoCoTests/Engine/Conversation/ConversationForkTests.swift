import Foundation
import Testing
@testable import CoCo

struct ConversationForkTests {

    private let chat  = UUID()
    private let copy  = UUID()
    private let agent = UUID()
    private let start = Date(timeIntervalSince1970: 1_000)

    /// Two turns: a question, a word, a tool and an answer, then another question.
    private func source() async -> (InMemoryConversationSource, [MessageSnapshot]) {
        let source = InMemoryConversationSource()
        var said: [MessageSnapshot] = []
        said.append(await source.appendMessage(in: chat, text: "One?", createdAt: start))
        await source.appendEvent(in: chat, authorID: agent, type: .executionStarted, timestamp: start + 1)
        said.append(await source.appendMessage(in: chat, authorID: agent, text: "Looking.", createdAt: start + 2))
        await source.appendEvent(in: chat, authorID: agent, type: .toolCompleted, summary: "Read a.swift", timestamp: start + 3)
        said.append(await source.appendMessage(
            in: chat, authorID: agent, text: "Yes.", createdAt: start + 4,
            quotes: [MessageQuote(messageID: said[0].id, authorID: nil, text: "One?")]
        ))
        await source.appendEvent(in: chat, authorID: agent, type: .executionCompleted, timestamp: start + 11)
        said.append(await source.appendMessage(in: chat, text: "Two?", createdAt: start + 20))
        return (source, said)
    }

    @Test("A fork from an answer has its whole turn, ids of its own and quotes that follow, and leaves the chat alone")
    func answer() async throws {
        let (source, said) = await source()
        let before = await source.exportState()
        _ = try #require(await source.fork(chat, through: said[2].id, into: copy))
        let after = await source.exportState()
        let messages = try #require(after.messages[copy])
        #expect(messages.map(\.text) == ["One?", "Looking.", "Yes."])
        #expect(Set(messages.map(\.id)).isDisjoint(with: said.map(\.id)))
        #expect(messages[2].quotes.first?.messageID == messages[0].id)
        #expect(after.messages[chat] == before.messages[chat] && after.events[chat] == before.events[chat])

        let items = ConversationProjection.project(try await TranscriptWindow.opening(copy, around: nil, from: source))
        #expect(items.last?.turn == TurnStatus(ending: .completed, duration: 10))
        #expect(await source.fork(chat, through: UUID(), into: UUID()) == nil)
    }

    @Test("A fork from the middle of a turn neither runs on nor says a time")
    func middle() async throws {
        let (source, said) = await source()
        _ = await source.fork(chat, through: said[1].id, into: copy)
        let items = ConversationProjection.project(try await TranscriptWindow.opening(copy, around: nil, from: source))
        #expect(RunningTurn(items) == nil)
        #expect(items.allSatisfy { $0.turn == nil })
    }

    @Test("An agent new to a chat is told what was said, and nothing when no agent spoke")
    func history() async throws {
        let (_, said) = await source()
        let text = try #require(ConversationFork.text("Two?", after: Array(said.prefix(3))))
        #expect(text.contains("User: One?\n\nAssistant: Looking.\n\nAssistant: Yes.") && text.hasSuffix("Two?"))
        #expect(ConversationFork.text("One?", after: [said[0]]) == nil)
    }

    @Test("It is told what was only said beside some lines of a file")
    func historyOfComments() async throws {
        let (source, said) = await source()
        let anchor  = CodeAnchor(path: "Sources/a.swift", lines: 2...3, baseHash: "")
        let comment = await source.appendMessage(
            in: chat, text: "", createdAt: start + 21,
            quotes: [MessageQuote(id: UUID(), on: "let a = 1", at: anchor, note: "Why?"), MessageQuote(messageID: said[0].id, authorID: nil, text: "One?")]
        )
        let text = try #require(ConversationFork.text("And?", after: said + [comment]))
        #expect(text.contains("User: Two?\n\nUser: (On Sources/a.swift, lines 2-3) Why?\n\n---"))
    }
}
