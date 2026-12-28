#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// Words that come in many small pieces are written in groups, and none is lost or out of its place.
extension ProviderTurnAdapterTests {

    /// Keeps every write in the order it came.
    private actor WriteLog: ConversationWriting {

        private(set) var writes: [String] = []
        /// Holds the first update of a message until it is released, and none after it.
        private var gate: ConversationTurnIsolationTests.AsyncGate?

        init(gate: ConversationTurnIsolationTests.AsyncGate? = nil) {
            self.gate = gate
        }

        func appendMessage(
            in conversation: UUID, authorID: UUID?, text: String, createdAt: Date, delivery: MessageDelivery,
            quotes: [MessageQuote], attachments: [MessageAttachment], isSteered: Bool
        ) -> MessageSnapshot {
            writes.append("new \(delivery): \(text)")
            return MessageSnapshot(
                conversationID: conversation, authorID: authorID, text: text, createdAt: createdAt, sequence: writes.count, delivery: delivery
            )
        }

        func updateMessage(_ id: UUID, in conversation: UUID, text: String?, delivery: MessageDelivery?) async {
            let first = gate
            gate = nil
            await first?.enterAndWait()
            writes.append("\(delivery.map { "\($0)" } ?? "-"): \(text ?? "-")")
        }

        func appendEvent(
            in conversation: UUID, authorID: UUID?, type: ConversationEventType, summary: String, detail: String?,
            timestamp: Date, suggestions: [TerminalCommandSuggestion]
        ) -> ConversationEvent {
            writes.append("\(type): \(summary)")
            return ConversationEvent(
                conversationID: conversation, authorID: authorID, timestamp: timestamp, localOrder: writes.count, type: type, summary: summary
            )
        }

        func updateEvent(_ id: UUID, in conversation: UUID, summary: String) {
            writes.append("event: \(summary)")
        }

        func updateEvent(_ id: UUID, in conversation: UUID, detail: String?) {
            writes.append("detail: \(detail ?? "-")")
        }

        func appendInteraction(_ interaction: AgentInteraction, in conversation: UUID, authorID: UUID?) -> ConversationEvent {
            ConversationEvent(conversationID: conversation, timestamp: .now, localOrder: 0, type: .interaction)
        }

        func appendHandoff(_ handoff: ProviderHandoff, in conversation: UUID, at date: Date) {}
        func updateInteraction(_ interaction: AgentInteraction, in conversation: UUID) {}
        func fork(_ conversation: UUID, through messageID: UUID, into copy: UUID) -> [AgentInteraction]? { nil }
    }

    /// An hour never passes in a test, so what is written then was written for another reason.
    private func makeAdapter(
        _ log         : WriteLog,
        every interval: Duration = .seconds(3_600),
        onRefresh     : @escaping () -> Void = {}
    ) -> ProviderTurnAdapter {
        ProviderTurnAdapter(store: log, conversationID: UUID(), writeInterval: interval, onRefresh: onRefresh)
    }

    private func say(_ text: String) -> ProviderSessionUpdate { .agentMessageChunk(sessionID: "s", text: text) }
    private func think(_ text: String) -> ProviderSessionUpdate { .agentThoughtChunk(sessionID: "s", text: text) }
    private func tool(_ status: ProviderToolCallUpdate.Status) -> ProviderSessionUpdate {
        .toolCallUpdate(sessionID: "s", update: ProviderToolCallUpdate(toolCallID: "a", title: "ls", kind: .execute, status: status))
    }

    private func waitForLast(_ expected: String, in log: WriteLog) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(5)
        while await log.writes.last != expected {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return true
    }

    @Test("Five hundred pieces are two writes and the exact text, whole before the turn ends")
    func groupsWords() async {
        let log       = WriteLog()
        var refreshes = 0
        let adapter   = makeAdapter(log) { refreshes += 1 }
        let pieces    = (0..<500).map { ["\($0)", " è", "\n\n", "👩‍👩‍👧 ", "  "][$0 % 5] }
        for piece in pieces { await adapter.consume(say(piece)) }
        #expect(await log.writes == ["new responding: 0"])
        #expect(refreshes == 1)

        await adapter.consume(.turnCompleted(sessionID: "s", stopReason: "end_turn"))
        await adapter.finishIfNeeded()
        #expect(await log.writes == ["new responding: 0", "completed: \(pieces.joined())", "executionCompleted: "])
    }

    @Test("A thought is whole before the answer or the end that follows it", arguments: [true, false])
    func groupsThoughts(isAnswered: Bool) async {
        let log     = WriteLog()
        let adapter = makeAdapter(log)
        let pieces  = (0..<500).map { "\($0) " }
        for piece in pieces { await adapter.consume(think(piece)) }
        #expect(await log.writes == ["toolStarted: Thought: 0"])

        if isAnswered { await adapter.consume(say("Done")) }
        await adapter.finishIfNeeded()
        let whole  = "event: Thought: \(pieces.joined().dropLast())"
        let answer = isAnswered ? ["new responding: Done", "completed: Done"] : []
        #expect(await log.writes == ["toolStarted: Thought: 0", whole] + answer + ["executionCompleted: "])
    }

    @Test("Whatever else the agent tells, the words before it are written first")
    func writesBeforeOtherNews() async {
        let log     = WriteLog()
        let adapter = makeAdapter(log)
        await adapter.consume(say("a"))
        await adapter.consume(say("b"))
        await adapter.consume(tool(.inProgress))
        await adapter.consume(say("c"))
        await adapter.consume(say("d"))
        // Ends in the middle of a sentence, which goes on.
        await adapter.consume(tool(.completed))
        await adapter.consume(say("e"))
        await adapter.consume(.permissionRequested(ProviderPermissionRequest(requestID: 1, sessionID: "s", toolCall: nil, options: [])))
        #expect(await log.writes.last == "responding: cde")
        await adapter.consume(say("f"))
        await adapter.consume(.agentMessageEnded(sessionID: "s"))
        #expect(await log.writes == [
            "new responding: a", "completed: ab", "toolStarted: Ran ls…",
            "new responding: c", "responding: cd", "toolCompleted: Ran ls",
            "responding: cde", "completed: cdef",
        ])
    }

    @Test("Who listens hears all of a message each time it is written, and its end before the next one begins")
    func tellsWords() async {
        let log     = WriteLog()
        var heard   : [String] = []
        var messages: [UUID] = []
        let adapter = ProviderTurnAdapter(
            store         : log,
            conversationID: UUID(),
            writeInterval : .seconds(3_600),
            onWords       : { text, message, goesOn in
                heard.append(text + (goesOn ? "…" : ""))
                if messages.last != message { messages.append(message) }
            },
            onRefresh     : {}
        )
        await adapter.consume(say(" "))
        await adapter.consume(say("a"))
        await adapter.consume(say("b"))
        #expect(heard == [" a…"])
        await adapter.consume(tool(.inProgress))
        await adapter.consume(say("c"))
        await adapter.consume(say("d"))
        await adapter.consume(tool(.completed))
        #expect(heard == [" a…", " ab", "c…", "cd…"] && messages.count == 2)

        // Stopped, the last words are heard too.
        await adapter.consume(say("e"))
        adapter.detach()
        await adapter.interrupt()
        #expect(heard.last == "cde" && heard.count == 5 && messages.count == 2)
    }

    @Test("A stop loses none of the words that came before it")
    func stopsWithEveryWord() async {
        let log     = WriteLog()
        let adapter = makeAdapter(log)
        for piece in ["a", "b", "c"] { await adapter.consume(say(piece)) }
        adapter.detach()
        await adapter.interrupt()
        #expect(await log.writes == ["new responding: a", "interrupted: abc"])

        let thinking = WriteLog()
        let other    = makeAdapter(thinking)
        for piece in ["a", "b", "c"] { await other.consume(think(piece)) }
        await other.interrupt()
        #expect(await thinking.writes == ["toolStarted: Thought: a", "event: Thought: abc"])
    }

    @Test("Words are written by themselves when nothing follows them, those that came during a write too")
    func writesInTime() async {
        let gate    = ConversationTurnIsolationTests.AsyncGate()
        let log     = WriteLog(gate: gate)
        let adapter = makeAdapter(log, every: .milliseconds(1))
        await adapter.consume(say("a"))
        await adapter.consume(say("b"))
        await gate.waitUntilEntered()
        await adapter.consume(say("c"))
        await gate.release()
        #expect(await waitForLast("responding: abc", in: log))
        await adapter.consume(say("d"))
        #expect(await waitForLast("responding: abcd", in: log))
        #expect(await log.writes == ["new responding: a", "responding: ab", "responding: abc", "responding: abcd"])
    }

    @Test("A write under way lands before the last one, and what came meanwhile is in it")
    func keepsWritesInOrder() async {
        let gate    = ConversationTurnIsolationTests.AsyncGate()
        let log     = WriteLog(gate: gate)
        let adapter = makeAdapter(log, every: .zero)
        await adapter.consume(say("a"))
        await adapter.consume(say("b"))
        await gate.waitUntilEntered()
        await adapter.consume(say("c"))
        let ending = Task { await adapter.finishIfNeeded() }
        for _ in 0..<20 { await Task.yield() }
        await gate.release()
        await ending.value
        #expect(await log.writes == ["new responding: a", "responding: ab", "completed: abc", "executionCompleted: "])
    }
}
#endif
