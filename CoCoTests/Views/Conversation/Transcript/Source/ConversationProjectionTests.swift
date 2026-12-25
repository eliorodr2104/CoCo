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

    @Test("A plan and a notice are rows of their own, over the tools under way, which they do not part")
    func plansAndNotices() async throws {
        let source = InMemoryConversationSource()
        let id     = UUID()
        let start  = Date(timeIntervalSince1970: 1_000)
        let steps  = [PlanStep("Look", .completed), PlanStep("Fix", .inProgress), PlanStep("Test")]
        await source.appendEvent(in: id, type: .executionStarted, timestamp: start)
        await source.appendEvent(in: id, type: .toolStarted, summary: "Ran make…", detail: "so far", timestamp: start + 1)
        await source.appendEvent(in: id, type: .planUpdated, summary: PlanStep.written(steps), timestamp: start + 2)
        await source.appendEvent(in: id, type: .notice, summary: "Trying again", timestamp: start + 3)
        let working = ConversationProjection.project(try await TranscriptWindow.opening(id, around: nil, from: source))
        #expect(working.dropFirst().prefix(2).map(\.kind) == [.plan(steps, isLive: true), .notice("Trying again")])
        #expect(working.count == 4 && working.last?.isRunningTools == true)
        guard case .toolRun(let running, _, _, _)? = working.last?.kind else { return #expect(Bool(false), "No tools") }
        #expect(running.map(\.output) == ["so far"])

        await source.appendEvent(in: id, type: .toolCompleted, summary: "Ran make", detail: "all of it", timestamp: start + 4)
        let done = ConversationProjection.project(try await TranscriptWindow.opening(id, around: nil, from: source))
        guard case .toolRun(let ended, _, _, _)? = done.last?.kind else { return #expect(Bool(false), "No tools") }
        #expect(ended.map(\.output) == ["all of it"] && ended.map(\.duration) == [3])

        let text = RowPreparation.preparedText(for: done[1], assistantName: "", pipeline: MarkdownContent()).string
        #expect(text == "Plan   1 of 3 done\nLook\nFix\nTest")
        #expect(TranscriptWording.accessibilityLabel(for: done[1], assistantName: "", content: nil) == "Plan, 1 of 3 done: Look, done; Fix, in progress; Test, not started")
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

    @Test("A turn says how it ended and how long it took once, on its last message or on a line of its own", arguments: [
        (ConversationEventType.executionCompleted, true, "Finished · 2m 05s"), (.executionStopped, true, "Stopped · 2m 05s"),
        (.executionCompleted, false, "Finished"),
    ])
    func turnStatus(ending: ConversationEventType, isStartKnown: Bool, label: String) async throws {
        let source = InMemoryConversationSource()
        let id     = UUID()
        let start  = Date(timeIntervalSince1970: 1_000)
        if isStartKnown { await source.appendEvent(in: id, type: .executionStarted, timestamp: start) }
        await source.appendMessage(in: id, authorID: UUID(), text: "Looking.", createdAt: start + 1)
        await source.appendEvent(in: id, type: .toolCompleted, summary: "Read a.swift", timestamp: start + 2)
        await source.appendMessage(in: id, authorID: UUID(), text: "Yes.", createdAt: start + 3)
        await source.appendEvent(in: id, type: ending, timestamp: start + 125)

        let items = ConversationProjection.project(try await TranscriptWindow.opening(id, around: nil, from: source))
        let said  = items.compactMap { item in item.turn?.label ?? { if case .turnEnded(let status) = item.kind { status.label } else { nil } }() }
        #expect(said == [label])
        // What it says on its way has no time of its own.
        #expect(items.first { $0.copyText == "Looking." }?.endsGroup == false)
    }

    @Test("Two messages of the agent's stand further apart than two of its tools, and turns furthest")
    func spacing() {
        func item(_ kind: TranscriptItem.Kind) -> TranscriptItem {
            TranscriptItem(id: .event(UUID()), kind: kind, date: .now, authorID: nil, continuesGroup: true)
        }
        let reply  = item(.assistantReply(text: "a", isInterrupted: false))
        let person = item(.personMessage(text: "a", delivery: .completed, badge: nil))
        let tools  = item(.toolRun(steps: [], isExpanded: false, ending: .completed, duration: nil))
        #expect(RowSpacing.between(tools, and: tools) < RowSpacing.between(reply, and: reply))
        #expect(RowSpacing.between(reply, and: reply) < RowSpacing.between(reply, and: person))
    }
}
