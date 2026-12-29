#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// What a turn tells besides its words: edits, a plan, notices, and what a command prints while it runs.
extension ProviderTurnAdapterTests {

    private func events(_ type: ConversationEventType, in chat: UUID, of source: InMemoryConversationSource) async -> [ConversationEvent] {
        await source.exportState().events[chat, default: []].filter { $0.type == type }
    }

    @Test("A command shows what it prints while it runs, and once it is over has it only once")
    func liveOutput() async throws {
        let source  = InMemoryConversationSource()
        let chat    = UUID()
        let adapter = ProviderTurnAdapter(store: source, conversationID: chat, writeInterval: .milliseconds(1), onRefresh: {})
        func tell(_ status: ProviderToolCallUpdate.Status, _ output: String?) async {
            await adapter.consume(.toolCallUpdate(sessionID: "s", update: ProviderToolCallUpdate(toolCallID: "a", title: "make", kind: .execute, status: status, output: output)))
        }
        await tell(.inProgress, nil)
        await tell(.inProgress, "one")
        await tell(.inProgress, String(repeating: "x\n", count: 50_000) + "two")
        let limit = ContinuousClock.now + .seconds(5)
        while await events(.toolStarted, in: chat, of: source).first?.detail?.hasSuffix("two") != true, ContinuousClock.now < limit { await Task.yield() }
        let running = await events(.toolStarted, in: chat, of: source)
        #expect(running.count == 1 && running[0].detail?.hasSuffix("two") == true && (running[0].detail?.utf8.count ?? 0) <= LiveOutput.limit)

        await tell(.completed, "all")
        #expect(await events(.toolStarted, in: chat, of: source).map(\.detail) == [nil])
        #expect(await events(.toolCompleted, in: chat, of: source).map(\.detail) == ["all"])
    }

    @Test("What a tool read is not shown while it runs either")
    func onlyCommandsShowOutput() async throws {
        let source  = InMemoryConversationSource()
        let chat    = UUID()
        let adapter = ProviderTurnAdapter(store: source, conversationID: chat, writeInterval: .zero, onRefresh: {})
        for output in [nil, "secret"] {
            await adapter.consume(.toolCall(sessionID: "s", update: ProviderToolCallUpdate(toolCallID: "a", title: "a", kind: .read, status: .inProgress, output: output)))
        }
        try await Task.sleep(for: .milliseconds(20))
        #expect(await events(.toolStarted, in: chat, of: source).map(\.detail) == [nil])
    }

    @Test("A turn has one plan and one notice of a kind, which change in place, and an edit keeps its patch")
    func plansNoticesAndEdits() async throws {
        let source  = InMemoryConversationSource()
        let chat    = UUID()
        let adapter = ProviderTurnAdapter(store: source, conversationID: chat, onRefresh: {})
        await adapter.consume(.agentMessageChunk(sessionID: "s", text: "Half"))
        for state in [PlanStep.State.inProgress, .completed] { await adapter.consume(.plan(sessionID: "s", entries: [PlanStep("Fix", state)])) }
        for attempt in 1...3 { await adapter.consume(.notice(sessionID: "s", .retrying("busy", attempt: attempt, of: 3))) }
        await adapter.consume(.notice(sessionID: "s", .modelChanged(from: "a", to: "b")))
        await adapter.consume(.agentMessageChunk(sessionID: "s", text: " and half"))
        let patch = ToolDiff.patch(codexChanges: [.object(["path": .string("a"), "diff": .string("x"), "kind": .object(["type": .string("add")])])])
        // The end does not repeat the patch.
        for (status, diff) in [(.inProgress, patch), (.completed, nil)] as [(ProviderToolCallUpdate.Status, String?)] {
            await adapter.consume(.toolCallUpdate(sessionID: "s", update: ProviderToolCallUpdate(toolCallID: "e", title: "a", kind: .edit, status: status, output: "done", diff: diff)))
        }
        await adapter.finishIfNeeded()

        #expect(await events(.planUpdated, in: chat, of: source).map(\.summary) == ["[x] Fix"])
        #expect(await events(.notice, in: chat, of: source).map(\.summary) == ["Retrying 3/3 · Busy", "Model changed from a to b"])
        #expect(await events(.toolCompleted, in: chat, of: source).map(\.detail) == [patch])
        #expect(await source.exportState().messages[chat]?.map(\.text) == ["Half and half"])
    }
}
#endif
