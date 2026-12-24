import Foundation
import Testing
@testable import CoCo

@Suite("The transcript's window as the chat goes on")
struct TranscriptWindowTests {

    private let source = InMemoryConversationSource()
    private let chat   = UUID()
    private let agent  = UUID()
    private let limit  = TranscriptWindow.messageLimit

    private func date(_ second: Int) -> Date { Date(timeIntervalSince1970: 1_000_000 + Double(second)) }

    /// Message `number`, by turns the person's and the agent's.
    @discardableResult
    private func say(_ number: Int, delivery: MessageDelivery = .completed) async -> MessageSnapshot {
        await source.appendMessage(
            in: chat, authorID: number.isMultiple(of: 2) ? agent : nil, text: "\(number)", createdAt: date(number), delivery: delivery
        )
    }

    @Test("It never holds more than its limit as messages arrive, and what it let go of can be read again")
    func staysWithinTheLimit() async throws {
        await say(1)
        var window  = try await TranscriptWindow.opening(chat, around: nil, from: source)
        var largest = 0
        for number in 2 ... 2 * limit {
            // Each answer is written bit by bit, and read each time.
            let message = await say(number, delivery: number.isMultiple(of: 2) ? .responding : .completed)
            window  = try await window.refreshingTail(from: source)
            await source.updateMessage(message.id, in: chat, text: "\(number), all of it", delivery: .completed)
            window  = try await window.refreshingTail(from: source)
            largest = max(largest, window.messages.count)
        }
        #expect(largest == limit)
        #expect(window.messages.map(\.sequence) == Array(limit + 1 ... 2 * limit))
        #expect(window.messages.allSatisfy { $0.text.hasSuffix("all of it") })
        #expect(window.isAtNewest && !window.isAtOldest)

        let older = try await window.loadingOlder(from: source)
        #expect(older.messages.first?.sequence == limit + 1 - TranscriptWindow.pageSize)
        #expect(older.messages.count == limit)
    }

    @Test("A reader at the oldest messages keeps them, and the end is let go of instead")
    func keepsWhatIsRead() async throws {
        await say(1)
        var window = try await TranscriptWindow.opening(chat, around: nil, from: source)
        for number in 2 ... limit { await say(number) }
        window = try await window.refreshingTail(from: source)
        try #require(window.messages.count == limit && window.isAtOldest)

        await say(limit + 1)
        let kept = try await window.refreshingTail(from: source, reading: window.messages[0].id)
        #expect(kept.messages.map(\.sequence) == Array(1 ... limit))
        #expect(!kept.isAtNewest)
        #expect(kept.newestSequence == limit + 1)
        #expect(try await kept.loadingNewer(from: source).messages.last?.sequence == limit + 1)

        // One that is not among those to go changes nothing.
        let moved = try await window.refreshingTail(from: source, reading: window.messages[1].id)
        #expect(moved.isAtNewest && moved.messages.first?.sequence == 2)
    }

    @Test("A turn that says more than the limit is still running, and starts once when it is read back")
    func keepsTheTurn() async throws {
        await source.appendMessage(in: chat, text: "Go on", createdAt: date(0))
        let start  = await source.appendEvent(in: chat, authorID: agent, type: .executionStarted, timestamp: date(1))
        var window = try await TranscriptWindow.opening(chat, around: nil, from: source)
        for number in 2 ... limit + 20 {
            await source.appendMessage(in: chat, authorID: agent, text: "\(number)", createdAt: date(number))
            window = try await window.refreshingTail(from: source)
        }
        #expect(window.messages.count == limit)
        #expect(window.events.map(\.id) == [start.id])
        #expect(RunningTurn(ConversationProjection.project(window)) != nil)
        #expect(try await window.loadingOlder(from: source).events.map(\.id) == [start.id])

        await source.appendEvent(in: chat, authorID: agent, type: .executionCompleted, timestamp: date(limit + 21))
        window = try await window.refreshingTail(from: source)
        #expect(RunningTurn(ConversationProjection.project(window)) == nil)
    }

    @Test("Another agent is announced over the message it was sent, also once that message is on screen")
    func announcesAnotherAgent() async throws {
        for number in 1 ... 6 { await source.appendEvent(in: chat, type: .toolCompleted, summary: "Read \(number)", timestamp: date(number)) }
        await source.appendMessage(in: chat, authorID: agent, text: "Before", createdAt: date(7))
        let sent   = await source.appendMessage(in: chat, text: "Go on", createdAt: date(8))
        var window = try await TranscriptWindow.opening(chat, around: nil, from: source)
        window     = try await window.refreshingTail(from: source)

        await source.appendHandoff(ProviderHandoff(from: .claudeCode, to: .codex, model: "m"), in: chat, at: sent.createdAt)
        window = try await window.refreshingTail(from: source)
        let items = ConversationProjection.project(window)
        let index = try #require(items.firstIndex { if case .providerChanged = $0.kind { true } else { false } })
        #expect(items[index - 1].copyText == "Before" && items[index + 1].copyText == "Go on")
    }
}
