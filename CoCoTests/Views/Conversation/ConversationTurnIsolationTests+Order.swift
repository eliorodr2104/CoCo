#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// One turn after another in the same chat, when the first is slow to end.
extension ConversationTurnIsolationTests {

    /// Lets the agent's answer speak through the client it belongs to.
    private final class Speaker: Sendable {
        let client = Mutex<ScriptedFakeProviderClient?>(nil)

        func say(_ text: String, in sessionID: String) async {
            await client.withLock { $0 }?.emit(.agentMessageChunk(sessionID: sessionID, text: text))
        }
    }

    private struct Chat {
        let vm    : ConversationViewModel
        let source: InMemoryConversationSource
        let client: ScriptedFakeProviderClient
        let folder: URL

        func texts() async -> [String] {
            await source.exportState().messages[vm.conversationID]?.map(\.text) ?? []
        }

        func events() async -> [ConversationEvent] {
            await source.exportState().events[vm.conversationID] ?? []
        }
    }

    private func makeChat(
        servers      : [MCPServerConfig] = [],
        cancelHandler: (@Sendable (String) async -> Void)? = nil,
        answer       : @escaping @Sendable (Speaker, String, [ProviderContentBlock]) async -> String = { _, _, _ in "end_turn" }
    ) throws -> Chat {
        let folder  = try makeTempDir()
        let speaker = Speaker()
        let client  = ScriptedFakeProviderClient(
            provider     : .codex,
            sessionID    : "s",
            promptHandler: { sessionID, blocks in .success(await answer(speaker, sessionID, blocks)) },
            cancelHandler: cancelHandler
        )
        speaker.client.withLock { $0 = client }
        let source = InMemoryConversationSource()
        let vm = ConversationViewModel(
            conversationID: UUID(),
            source        : source,
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : ProviderRegistry(
                profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
                mcpServers   : servers,
                profileStore : ProviderProfileStore(fileURL: nil),
                mcpStore     : MCPServerStore(fileURL: nil),
                clientFactory: { _, _, _ in client }
            )
        )
        vm.workingDirectoryProvider = { _ in folder }
        return Chat(vm: vm, source: source, client: client, folder: folder)
    }

    private func send(_ text: String, _ vm: ConversationViewModel) {
        vm.composer.draft = text
        vm.sendOrQueue()
    }

    @Test("A message sent after Stop waits for the stopped turn to be over, and hears nothing of it")
    func waitsForTheStoppedTurn() async throws {
        let gateA = AsyncGate()
        let chat  = try makeChat(answer: { speaker, sessionID, blocks in
            if blocks.first == .text("A") {
                await gateA.enterAndWait()
                await speaker.say("late A", in: sessionID)
                return "cancelled"
            }
            await speaker.say("answer B", in: sessionID)
            return "end_turn"
        })
        defer { try? FileManager.default.removeItem(at: chat.folder) }
        var answered = 0
        chat.vm.onAnswered = { _ in answered += 1 }

        send("A", chat.vm)
        await gateA.waitUntilEntered()
        chat.vm.stop()
        send("B", chat.vm)
        try await Task.sleep(for: .milliseconds(100))
        #expect(await chat.client.stats().prompts.map(\.text) == ["A"])

        await gateA.release()
        #expect(await waitUntil { answered == 1 })
        #expect(await chat.client.stats().prompts.map(\.sessionID) == ["s", "s"])
        #expect(await chat.texts() == ["A", "B", "answer B"])
    }

    @Test("A turn its agent never ends keeps its session: the next has its own, and is heard to the end")
    func leavesAStuckTurnBehind() async throws {
        let gateA = AsyncGate()
        let gateB = AsyncGate()
        let chat  = try makeChat(answer: { speaker, sessionID, blocks in
            if blocks.first == .text("A") {
                await gateA.enterAndWait()
                await speaker.say("late A", in: sessionID)
                return "cancelled"
            }
            await speaker.say("first ", in: sessionID)
            await gateB.enterAndWait()
            await speaker.say("second", in: sessionID)
            return "end_turn"
        })
        defer { try? FileManager.default.removeItem(at: chat.folder) }
        chat.vm.turnEndLimit = .milliseconds(100)
        var answered = 0
        chat.vm.onAnswered = { _ in answered += 1 }

        send("A", chat.vm)
        await gateA.waitUntilEntered()
        chat.vm.stop()
        send("B", chat.vm)
        await gateB.waitUntilEntered()
        // A comes back in the middle of B.
        await gateA.release()
        try await Task.sleep(for: .milliseconds(50))
        await gateB.release()

        #expect(await waitUntil { answered == 1 })
        #expect(await chat.client.stats().prompts.map(\.sessionID) == ["s", "s-2"])
        #expect(await chat.texts() == ["A", "B", "first second"])
    }

    @Test("A turn is over only when everything the agent said was written")
    func finishesAfterTheLastWord() async throws {
        let words = (0..<300).map { "\($0) " }
        let chat  = try makeChat(answer: { speaker, sessionID, _ in
            for word in words { await speaker.say(word, in: sessionID) }
            return "end_turn"
        })
        defer { try? FileManager.default.removeItem(at: chat.folder) }
        var answered = 0
        chat.vm.onAnswered = { _ in answered += 1 }

        send("Count", chat.vm)
        #expect(await waitUntil { answered == 1 })
        let answer = try #require(await chat.source.exportState().messages[chat.vm.conversationID]?.last)
        #expect(answer.text == words.joined())
        #expect(answer.delivery == .completed)
        #expect(await chat.events().map(\.type) == [.executionStarted, .executionCompleted])
    }

    @Test("Stop, a new message, Stop: the message comes back, to the editor or ahead of the queue", arguments: [false, true])
    func givesTheMessageBack(isWritingAnother: Bool) async throws {
        let work   = AsyncGate()
        let ending = AsyncGate()
        let chat   = try makeChat(cancelHandler: { _ in await ending.enterAndWait() }, answer: { _, _, blocks in
            if blocks.first == .text("A") { await work.enterAndWait() }
            return "cancelled"
        })
        defer { try? FileManager.default.removeItem(at: chat.folder) }
        var finished = 0
        chat.vm.onTurnFinished = { _ in finished += 1 }
        let composer = chat.vm.composer

        send("A", chat.vm)
        await work.waitUntilEntered()
        chat.vm.stop()
        await ending.waitUntilEntered()
        send("B", chat.vm)
        try await Task.sleep(for: .milliseconds(30))
        if isWritingAnother { composer.draft = "C" }
        chat.vm.stop()

        #expect(!composer.isAnswering)
        #expect(composer.draft == (isWritingAnother ? "C" : "B"))
        #expect(composer.queue.map(\.text) == (isWritingAnother ? ["B"] : []))

        await ending.release()
        await work.release()
        #expect(await waitUntil { finished == 1 && chat.vm.runningConversationIDs.isEmpty })
        #expect(await chat.texts() == ["A"])
        #expect(await chat.events().filter { $0.type == .executionStopped }.count == 1)
    }

    @Test("A message that waits for a stop goes on waiting when another is sent now, and is gone with its chat")
    func keepsAWaitingMessageInLine() async throws {
        let work   = AsyncGate()
        let ending = AsyncGate()
        let chat   = try makeChat(cancelHandler: { _ in await ending.enterAndWait() }, answer: { _, _, blocks in
            if blocks.first == .text("A") { await work.enterAndWait() }
            return "end_turn"
        })
        defer { try? FileManager.default.removeItem(at: chat.folder) }
        var answered = 0
        chat.vm.onAnswered = { _ in answered += 1 }

        send("A", chat.vm)
        await work.waitUntilEntered()
        chat.vm.stop()
        await ending.waitUntilEntered()
        send("B", chat.vm)
        chat.vm.composer.draft = "C"
        let urgent = try #require(chat.vm.composer.enqueueCurrentDraft())
        chat.vm.sendNow(urgent.id)
        #expect(chat.vm.composer.draft.isEmpty)

        await ending.release()
        await work.release()
        #expect(await waitUntil { answered == 2 })
        #expect(await chat.client.stats().prompts.map(\.text) == ["A", "C", "B"])

        send("D", chat.vm)
        chat.vm.discardConversation(chat.vm.conversationID)
        #expect(chat.vm.draft(for: chat.vm.conversationID)?.hasContent == false)
    }

    @Test("An answer cut short says why, and what waits does not follow it")
    func tellsWhyItStopped() async throws {
        let gate = AsyncGate()
        let chat = try makeChat(answer: { _, _, _ in
            await gate.enterAndWait()
            return "max_tokens"
        })
        defer { try? FileManager.default.removeItem(at: chat.folder) }
        var failed = 0
        chat.vm.onTurnFailed = { _ in failed += 1 }

        send("Write a book", chat.vm)
        await gate.waitUntilEntered()
        chat.vm.composer.draft = "Next"
        let queued = try #require(chat.vm.composer.enqueueCurrentDraft())
        await gate.release()

        #expect(await waitUntil { failed == 1 })
        #expect(chat.vm.composer.queue == [queued])
        let last = try #require(await chat.events().last)
        #expect(last.type == .executionFailed)
        #expect(last.detail?.contains("token limit") == true)
    }

    @Test("An agent is given only the MCP servers it said it can reach")
    func respectsMCPCapabilities() async throws {
        let url  = try #require(URL(string: "https://example.com/mcp"))
        let chat = try makeChat(servers: [
            MCPServerConfig(name: "Local", transport: .stdio(command: "mcp", args: [], env: [:])),
            MCPServerConfig(name: "Web", transport: .http(url: url, headers: [:])),
            MCPServerConfig(name: "Events", transport: .sse(url: url, headers: [:])),
        ])
        defer { try? FileManager.default.removeItem(at: chat.folder) }
        var answered = 0
        chat.vm.onAnswered = { _ in answered += 1 }

        send("Hello", chat.vm)
        #expect(await waitUntil { answered == 1 })
        #expect(await chat.client.givenServers.map(\.name) == ["Local"])
    }
}
#endif
