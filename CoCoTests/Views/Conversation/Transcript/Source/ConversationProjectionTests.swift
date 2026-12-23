import Foundation
import Testing
@testable import CoCo

struct ConversationProjectionTests {

    @Test("Only the last tool line of a turn still going is running")
    func runningTools() async throws {
        let source = InMemoryConversationSource()
        let id     = UUID()
        let start  = Date(timeIntervalSince1970: 1_000)
        await source.appendEvent(in: id, type: .executionStarted, timestamp: start)
        await source.appendEvent(in: id, type: .toolCompleted, summary: "Read a.swift", timestamp: start + 1)
        await source.appendEvent(in: id, type: .toolCompleted, summary: "Read b.swift", timestamp: start + 3)
        await source.appendMessage(in: id, authorID: UUID(), text: "Looking.", createdAt: start + 4)
        await source.appendEvent(in: id, type: .toolStarted, summary: "Ran swift build…", timestamp: start + 5)

        let window = try await TranscriptWindow.opening(id, around: nil, from: source)
        let runs   = ConversationProjection.project(window).compactMap { item in
            if case .toolRun(_, _, let ending, let duration) = item.kind { (ending, duration) } else { nil }
        }
        #expect(runs.count == 2)
        #expect(runs.first?.0 == .completed)
        #expect(runs.first?.1 == 2)
        #expect(runs.last?.0 == nil)

        // Once the turn is over nothing is, not even a call whose end was never reported.
        await source.appendEvent(in: id, type: .executionCompleted, timestamp: start + 6)
        let ended = try await TranscriptWindow.opening(id, around: nil, from: source)
        #expect(ConversationProjection.project(ended).filter(\.isRunningTools).isEmpty)
    }

    @Test("Tools that are all back stop running once the agent answers, before the turn ends")
    func answersAfterTools() async throws {
        let source = InMemoryConversationSource()
        let id     = UUID()
        let start  = Date(timeIntervalSince1970: 1_000)
        await source.appendEvent(in: id, type: .executionStarted, timestamp: start)
        await source.appendEvent(in: id, type: .toolCompleted, summary: "Read a.swift", timestamp: start + 1)
        let working = try await TranscriptWindow.opening(id, around: nil, from: source)
        #expect(ConversationProjection.project(working).filter(\.isRunningTools).count == 1)

        await source.appendMessage(in: id, authorID: UUID(), text: "Yes.", createdAt: start + 2)
        let answering = try await TranscriptWindow.opening(id, around: nil, from: source)
        #expect(ConversationProjection.project(answering).filter(\.isRunningTools).isEmpty)
    }

    @Test("One line at a time says the agent is at work, and none does while it waits for the person")
    func workingLine() async throws {
        let source = InMemoryConversationSource()
        let id     = UUID()
        let start  = Date(timeIntervalSince1970: 1_000)
        func working() async throws -> [TranscriptItem] {
            let items = ConversationProjection.project(try await TranscriptWindow.opening(id, around: nil, from: source))
            #expect(RunningTurn(items) != nil)
            return items.filter { $0.kind == .thinking || $0.isRunningTools }
        }

        await source.appendEvent(in: id, type: .executionStarted, timestamp: start)
        #expect(try await working().map(TranscriptWording.working) == ["Thinking…"])

        await source.appendEvent(in: id, type: .toolStarted, summary: "Read a.swift…", timestamp: start + 1)
        #expect(try await working().map(\.isRunningTools) == [true])

        await source.appendEvent(in: id, type: .toolCompleted, summary: "Read a.swift", timestamp: start + 2)
        await source.appendMessage(in: id, authorID: UUID(), text: "Yes.", createdAt: start + 3)
        #expect(try await working().map(TranscriptWording.working) == ["Working…"])

        let question = AgentInteraction.Kind.question(
            prompt: "Which?", detail: nil, options: [], allowsMultipleSelection: false, allowsOther: true
        )
        await source.appendInteraction(AgentInteraction(kind: question, createdAt: start + 4), in: id, authorID: UUID())
        #expect(try await working().isEmpty)
    }
}
