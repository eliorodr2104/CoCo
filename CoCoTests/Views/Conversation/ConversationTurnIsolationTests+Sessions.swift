#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// A chat that goes on in the session its agent already has, and words that join a turn under way.
extension ConversationTurnIsolationTests {

    private actor RememberingAgent: ProviderClientProtocol {

        let provider = ModelProvider.codex
        let updates : AsyncStream<ProviderSessionUpdate>

        private let continuation: AsyncStream<ProviderSessionUpdate>.Continuation
        private let known       : Set<String>
        private let takesSteers : Bool
        private let gate        : AsyncGate?
        private var state       = ProviderConnectionState.disconnected

        private(set) var origins: [SessionOrigin] = []
        private(set) var prompts: [String] = []
        private(set) var steers : [String] = []

        init(known: Set<String> = [], takesSteers: Bool = false, gate: AsyncGate? = nil) {
            self.known       = known
            self.takesSteers = takesSteers
            self.gate        = gate
            (updates, continuation) = AsyncStream.makeStream()
        }

        func connectionState() async -> ProviderConnectionState { state }
        func connect() async throws(ProviderError) { state = .ready(agentName: "Agent", capabilities: ProviderCapabilities(resumeSession: true)) }
        func disconnect() async { continuation.finish() }
        func cancel(sessionID: String) async throws(ProviderError) {}
        func remoteSessionID(for sessionID: String) async -> String? { sessionID }
        func newSession(cwd: String, mcpServers: [MCPServerConfig]) async throws(ProviderError) -> String { "new" }

        func openSession(cwd: String, mcpServers: [MCPServerConfig], from origin: SessionOrigin) async throws(ProviderError) -> OpenedSession {
            origins.append(origin)
            if case .resume(let id) = origin, known.contains(id) { return OpenedSession(id: id, remembers: true) }
            return OpenedSession(id: "new", remembers: false)
        }

        func prompt(sessionID: String, blocks: [ProviderContentBlock]) async throws(ProviderError) -> String {
            prompts.append(blocks.compactMap(\.plainText).joined())
            if prompts.count == 1 { await gate?.enterAndWait() }
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: "end_turn"))
            return "end_turn"
        }

        func steer(sessionID: String, blocks: [ProviderContentBlock]) async -> Bool {
            steers.append(blocks.compactMap(\.plainText).joined())
            return takesSteers
        }
    }

    private func makeChat(
        with agent: RememberingAgent,
        in folder : URL,
        source    : InMemoryConversationSource = InMemoryConversationSource(),
        id        : UUID = UUID()
    ) -> ConversationViewModel {
        let vm = ConversationViewModel(
            conversationID: id,
            source        : source,
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : ProviderRegistry(
                profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
                profileStore : ProviderProfileStore(fileURL: nil),
                mcpStore     : MCPServerStore(fileURL: nil),
                clientFactory: { _, _, _ in agent }
            )
        )
        vm.workingDirectoryProvider = { _ in folder }
        vm.composer.selectModel(ModelSelection(provider: .codex, model: "m", effort: .medium))
        return vm
    }

    @Test("A steered message is in the chat and with the agent once, whether the turn takes it or not", arguments: [true, false])
    func steersIntoTheTurn(isTaken: Bool) async throws {
        let folder = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let gate   = AsyncGate()
        let agent  = RememberingAgent(takesSteers: isTaken, gate: gate)
        let source = InMemoryConversationSource()
        let vm     = makeChat(with: agent, in: folder, source: source)

        vm.composer.draft = "A"
        vm.sendOrQueue()
        await gate.waitUntilEntered()
        vm.composer.draft = "more"
        vm.steer()
        // Taken, it leaves the strip at once; refused, it stays there until the turn is over.
        #expect(await waitUntil { vm.composer.waitingSteered.isEmpty } == isTaken)
        #expect(await agent.steers == ["more"])
        #expect(await source.exportState().messages[vm.conversationID]?.map(\.text) == (isTaken ? ["A", "more"] : ["A"]))

        await gate.release()
        #expect(await waitUntil { !vm.composer.isAnswering && vm.composer.waitingSteered.isEmpty })
        #expect(await agent.prompts == (isTaken ? ["A"] : ["A", "more"]))
        let messages = await source.exportState().messages[vm.conversationID] ?? []
        #expect(messages.map(\.text) == ["A", "more"])
        #expect(messages.map(\.isSteered) == [false, true])
    }

    @Test("What was written for another model is not steered into this one's turn")
    func keepsAMessageForAnotherModel() async throws {
        let folder = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let gate  = AsyncGate()
        let agent = RememberingAgent(takesSteers: true, gate: gate)
        let vm    = makeChat(with: agent, in: folder)

        vm.composer.draft = "A"
        vm.sendOrQueue()
        await gate.waitUntilEntered()
        vm.composer.selectModel(ModelSelection(provider: .codex, model: "other", effort: .medium))
        vm.composer.draft = "more"
        vm.steer()
        await gate.release()
        #expect(await waitUntil { !vm.composer.isAnswering && vm.composer.waitingSteered.isEmpty })
        #expect(await agent.steers.isEmpty)
        #expect(await agent.prompts == ["A", "more"])
    }

    private enum Past: CaseIterable, Sendable {
        case remembered, forgotten, answeredByAnother
    }

    @Test("After a relaunch the chat goes on in its session; an agent that lost it, or missed some of it, is told", arguments: Past.allCases)
    private func goesOnAfterARelaunch(past: Past) async throws {
        let folder = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let id     = UUID()
        let source = InMemoryConversationSource()
        await source.appendMessage(in: id, text: "one")
        await source.appendMessage(in: id, authorID: UUID(), text: "re: one")
        if past == .answeredByAnother {
            await source.appendHandoff(ProviderHandoff(from: .codex, to: .claudeCode, model: "Claude"), in: id, at: .now)
        }
        let agent = RememberingAgent(known: past == .forgotten ? [] : ["old"])
        let vm    = makeChat(with: agent, in: folder, source: source, id: id)
        vm.restoreSessionBindings([
            PersistedConversationSnapshot.SessionBinding(
                conversationID: id,
                provider      : .codex,
                sessionID     : "old",
                profilePath   : "codex",
                cwd           : folder.standardizedFileURL.path
            ),
        ])

        vm.composer.draft = "two"
        vm.sendOrQueue()
        #expect(await waitUntil { !vm.composer.isAnswering })
        #expect(await agent.origins == [past == .answeredByAnother ? .new : .resume("old")])
        let prompt = try #require(await agent.prompts.first)
        #expect(prompt.hasSuffix("two"))
        #expect(prompt.contains("re: one") == (past != .remembered))
        #expect(vm.snapshotSessionBindings().map(\.sessionID) == [past == .remembered ? "old" : "new"])
    }
}
#endif
