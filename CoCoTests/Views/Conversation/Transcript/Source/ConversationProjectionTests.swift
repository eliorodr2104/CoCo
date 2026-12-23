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
}
