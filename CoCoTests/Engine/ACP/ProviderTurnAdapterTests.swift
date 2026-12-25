#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct ProviderTurnAdapterTests {

    @Test("What the agent says before and after a tool are two messages, and a late end splits none")
    func messages() async throws {
        let source  = InMemoryConversationSource()
        let chat    = UUID()
        let adapter = ProviderTurnAdapter(store: source, conversationID: chat, onRefresh: {})
        func call(_ id: String, _ status: ProviderToolCallUpdate.Status, output: String? = nil) -> ProviderSessionUpdate {
            .toolCall(sessionID: "s", update: ProviderToolCallUpdate(
                toolCallID: id, title: status == .inProgress ? "git status" : nil, kind: status == .inProgress ? .execute : nil,
                status: status, output: output
            ))
        }
        await adapter.beginTurn()
        await adapter.consume(.agentMessageChunk(sessionID: "s", text: "Let me look."))
        await adapter.consume(call("a", .inProgress))
        await adapter.consume(.agentMessageChunk(sessionID: "s", text: "It is "))
        // Said without its title, as some agents do.
        await adapter.consume(call("a", .completed, output: "\u{1B}[32mOn branch main\u{1B}[0m"))
        await adapter.consume(.agentMessageChunk(sessionID: "s", text: "clean."))
        await adapter.consume(.agentMessageEnded(sessionID: "s"))
        await adapter.consume(.agentMessageChunk(sessionID: "s", text: "Done."))
        await adapter.finishIfNeeded()

        let state = await source.exportState()
        #expect(state.messages[chat]?.map(\.text) == ["Let me look.", "It is clean.", "Done."])
        #expect(state.messages[chat]?.allSatisfy { $0.delivery == .completed } == true)
        #expect(state.events[chat]?.first { $0.type == .toolCompleted }?.detail == "On branch main")
    }

    @Test("A thought is kept whole as it comes, and each one is a step of its own")
    func thoughts() async throws {
        let source  = InMemoryConversationSource()
        let chat    = UUID()
        let adapter = ProviderTurnAdapter(store: source, conversationID: chat, onRefresh: {})
        func think(_ text: String) async { await adapter.consume(.agentThoughtChunk(sessionID: "s", text: text)) }

        let long = String(repeating: "word ", count: 60) + "end"
        await think(" ")
        await think("First ")
        await think(long)
        await adapter.consume(.toolCall(sessionID: "s", update: ProviderToolCallUpdate(toolCallID: "a", title: "a.swift", kind: .read, status: .completed)))
        await think("Second.\n\n")
        await think("Still second.\n\n")
        await adapter.consume(.agentMessageChunk(sessionID: "s", text: "Done"))
        await think("Third")

        let events = await source.exportState().events[chat, default: []]
        #expect(events.map(\.summary) == [
            "Thought: First \(long)", "Read a.swift", "Thought: Second.\n\nStill second.", "Thought: Third",
        ])
        #expect(ToolStep(events[0]).target == "First \(long)")
    }

    @Test("What was deleted or moved does not read as edited", arguments: [
        (ProviderToolCallUpdate.Kind.delete, "Delete a.swift", "Deleted a.swift", "Delete"),
        (.delete, "a.swift", "Deleted a.swift", "Delete"),
        (.move, "Move a.swift to b.swift", "Moved a.swift to b.swift", "Move"),
    ])
    func deletions(kind: ProviderToolCallUpdate.Kind, title: String, expected: String, order: String) async throws {
        for status in [ProviderToolCallUpdate.Status.completed, .failed] {
            let source  = InMemoryConversationSource()
            let chat    = UUID()
            let adapter = ProviderTurnAdapter(store: source, conversationID: chat, onRefresh: {})
            for state in [.inProgress, status] {
                await adapter.consume(.toolCall(sessionID: "s", update: ProviderToolCallUpdate(toolCallID: "a", title: title, kind: kind, status: state)))
            }
            var steps: [ToolStep] = []
            for event in await source.exportState().events[chat, default: []] { ToolStep.record(event, in: &steps) }
            #expect(steps.count == 1)
            #expect(steps.first?.label == (status == .failed ? "\(order) failed" : String(expected.prefix { $0 != " " })))
            #expect(steps.first?.line.hasSuffix(String(expected.drop { $0 != " " })) == true)
            #expect(steps.first?.label(isLive: true).hasPrefix(order.dropLast()) == true)
        }
    }

    @Test("An interrupted turn keeps what it said, marked as cut short, and takes in nothing more")
    func interrupts() async {
        let source  = InMemoryConversationSource()
        let chat    = UUID()
        let adapter = ProviderTurnAdapter(store: source, conversationID: chat, onRefresh: {})
        await adapter.consume(.agentMessageChunk(sessionID: "s", text: "Whole."))
        await adapter.consume(.agentMessageEnded(sessionID: "s"))
        // The last words are still being written as it is interrupted.
        let writing = Task { await adapter.consume(.agentMessageChunk(sessionID: "s", text: "Half")) }
        await Task.yield()
        await adapter.interrupt()
        await writing.value
        await adapter.consume(.agentMessageChunk(sessionID: "s", text: " more"))
        await adapter.finishIfNeeded()

        let state = await source.exportState()
        #expect(state.messages[chat]?.first?.delivery == .completed)
        #expect(state.messages[chat]?.dropFirst().allSatisfy { $0.text == "Half" && $0.delivery == .interrupted } == true)
        #expect(state.events[chat] == nil)
    }

    @Test("Cut loose, it writes nothing more, and still tells when its turn is over")
    func detaches() async throws {
        let source  = InMemoryConversationSource()
        let chat    = UUID()
        let adapter = ProviderTurnAdapter(store: source, conversationID: chat, onRefresh: {})
        adapter.detach()
        await adapter.consume(.agentMessageChunk(sessionID: "s", text: "late"))
        #expect(await source.exportState().messages[chat] == nil)

        #expect(await !adapter.waitUntilDrained(within: .milliseconds(20)))
        await adapter.consume(.turnCompleted(sessionID: "s", stopReason: "cancelled"))
        #expect(await adapter.waitUntilDrained(within: .zero))
    }

    @Test("A long output keeps its ends, a failure its exit code, and what a tool read is not kept")
    func outputs() async throws {
        let source  = InMemoryConversationSource()
        let chat    = UUID()
        let adapter = ProviderTurnAdapter(store: source, conversationID: chat, onRefresh: {})
        let long    = "start" + String(repeating: "x", count: 50_000) + "end"
        for (id, kind, status, output, code) in [
            ("a", .execute, .completed, long, nil), ("b", .execute, .failed, "no", 2), ("c", .read, .completed, "secret", nil),
        ] as [(String, ProviderToolCallUpdate.Kind, ProviderToolCallUpdate.Status, String, Int?)] {
            await adapter.consume(.toolCall(sessionID: "s", update: ProviderToolCallUpdate(
                toolCallID: id, title: id, kind: kind, status: status, output: output, exitCode: code
            )))
        }
        let details = await source.exportState().events[chat]?.map(\.detail) ?? []
        #expect(details[0]?.hasPrefix("start") == true && details[0]?.hasSuffix("end") == true && (details[0]?.count ?? 0) < 13_000)
        #expect(details[1] == "Exit code 2\nno")
        #expect(details[2] == nil)
    }

    @Test("A tool's result is read in each of the forms agents write it")
    func results() {
        #expect(ProviderToolCallUpdate.text(of: .string("a")) == "a")
        #expect(ProviderToolCallUpdate.text(of: .array([.object(["type": .string("content"), "content": .object(["text": .string("b")])])])) == "b")
        #expect(ProviderToolCallUpdate.text(of: .object(["stdout": .string("c"), "stderr": .string("d")])) == "c\nd")
        #expect(ProviderToolCallUpdate.text(of: .null) == nil)
    }
}
#endif
