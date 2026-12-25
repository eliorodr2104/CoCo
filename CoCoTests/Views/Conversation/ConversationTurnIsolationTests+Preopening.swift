#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// A session that is opened while the first message is typed, and an agent nobody is signed in to.
extension ConversationTurnIsolationTests {

    /// Says yes to all it is asked, unless told to fail or to wait.
    private actor Agent: ProviderClientProtocol {

        let provider: ModelProvider
        let updates : AsyncStream<ProviderSessionUpdate>

        private let continuation: AsyncStream<ProviderSessionUpdate>.Continuation
        private let gate        : AsyncGate?
        private let failure     : ProviderError?
        private var state       = ProviderConnectionState.disconnected

        private(set) var folders: [String] = []
        private(set) var prompts: [(session: String, text: String)] = []

        init(_ provider: ModelProvider, gate: AsyncGate?, failure: ProviderError?) {
            self.provider = provider
            self.gate     = gate
            self.failure  = failure
            (updates, continuation) = AsyncStream.makeStream()
        }

        func connectionState() async -> ProviderConnectionState { state }
        func connect() async throws(ProviderError) { state = .ready(agentName: "Agent", capabilities: ProviderCapabilities()) }
        func disconnect() async {
            state = .disconnected
            continuation.finish()
        }
        func cancel(sessionID: String) async throws(ProviderError) {}
        func remoteSessionID(for sessionID: String) async -> String? { sessionID }

        func newSession(cwd: String, mcpServers: [MCPServerConfig]) async throws(ProviderError) -> String {
            folders.append(cwd)
            let id = "\(provider.rawValue)-\(folders.count)"
            await gate?.enterAndWait()
            if let failure { throw failure }
            continuation.yield(.commandsOffered(sessionID: id, commands: [AgentCommand(name: "of-\(id)")].compactMap(\.self)))
            return id
        }

        func prompt(sessionID: String, blocks: [ProviderContentBlock]) async throws(ProviderError) -> String {
            prompts.append((sessionID, blocks.compactMap(\.plainText).joined()))
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: "end_turn"))
            return "end_turn"
        }
    }

    /// The agents that were started, in order.
    private nonisolated final class Agents: Sendable {

        private let started = Mutex<[Agent]>([])
        let gate   : AsyncGate?
        let failure: ProviderError?

        var all: [Agent] { started.withLock { $0 } }

        init(gate: AsyncGate? = nil, failure: ProviderError? = nil) {
            self.gate    = gate
            self.failure = failure
        }

        func start(_ provider: ModelProvider) -> Agent {
            let agent = Agent(provider, gate: gate, failure: failure)
            started.withLock { $0.append(agent) }
            return agent
        }

        func opened() async -> Int {
            var count = 0
            for agent in all { count += await agent.folders.count }
            return count
        }
    }

    nonisolated private static let pause = Duration.milliseconds(20)

    private func makeChat(
        with agents: Agents,
        in folder  : URL,
        source     : InMemoryConversationSource = InMemoryConversationSource(),
        pause      : Duration? = pause
    ) -> ConversationViewModel {
        let vm = ConversationViewModel(
            conversationID: UUID(),
            source        : source,
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : ProviderRegistry(
                profiles     : [
                    .codex     : ProviderProfile(provider: .codex, bridge: .acp, executable: "codex", loginHint: "codex login"),
                    .claudeCode: ProviderProfile(provider: .claudeCode, bridge: .acp, executable: "claude"),
                ],
                profileStore : ProviderProfileStore(fileURL: nil),
                mcpStore     : MCPServerStore(fileURL: nil),
                clientFactory: { profile, _, _ in agents.start(profile.provider) }
            )
        )
        vm.workingDirectoryProvider = { _ in folder }
        vm.composer.selectModel(ModelSelection(provider: .codex, model: "m"))
        vm.preopenDelay = pause
        return vm
    }

    private func waitForSessions(_ count: Int, of agents: Agents) async -> Bool {
        for _ in 0..<300 {
            if await agents.opened() >= count { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    @Test("The session is opened once while the first message is typed, and is the one the message goes to")
    func opensAhead() async throws {
        let folder = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let agents = Agents()
        let vm     = makeChat(with: agents, in: folder)
        for text in ["/", "/o", "/of"] { vm.composer.typedDraft = text }
        // The commands of the session appear under the slash that is already there.
        #expect(await waitUntil { vm.composer.openPanel == .commands })
        #expect(vm.composer.commandMenu.matches.map(\.name) == ["of-codex-1"])
        #expect(vm.snapshotSessionBindings().isEmpty)
        #expect(vm.sessionUsage.isEmpty)
        vm.composer.typedDraft = "hello"
        try await Task.sleep(for: Self.pause * 4)

        vm.sendOrQueue()
        #expect(await waitUntil { !vm.composer.isAnswering })
        #expect(await agents.opened() == 1)
        #expect(await agents.all.first?.prompts.map(\.session) == ["codex-1"])
        #expect(await agents.all.first?.prompts.map(\.text) == ["hello"])
        #expect(vm.snapshotSessionBindings().map(\.sessionID) == ["codex-1"])
        #expect(vm.sessionUsage[vm.conversationID] != nil)

        // The chat has begun: nothing more is opened ahead in it.
        vm.composer.typedDraft = "more"
        try await Task.sleep(for: Self.pause * 4)
        #expect(await agents.opened() == 1)
    }

    @Test("A message sent while its session is being opened waits for that one")
    func waitsForTheSession() async throws {
        let folder = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let gate   = AsyncGate()
        let agents = Agents(gate: gate)
        let vm     = makeChat(with: agents, in: folder)
        vm.composer.typedDraft = "hello"
        await gate.waitUntilEntered()
        vm.sendOrQueue()
        try await Task.sleep(for: .milliseconds(50))
        #expect(await agents.opened() == 1)
        await gate.release()
        #expect(await waitUntil { !vm.composer.isAnswering })
        #expect(await agents.opened() == 1)
        #expect(await agents.all.first?.prompts.map(\.session) == ["codex-1"])
    }

    /// What comes between a key and the pause after it.
    private enum Change: CaseIterable, Sendable {
        case neverAsked, erased, anotherProvider, anotherChat, deleted, windowClosed, notOffered, noFolder, hasPast
    }

    @Test("No agent is started for what nobody is writing any more, or cannot be sent", arguments: Change.allCases)
    private func opensNothing(change: Change) async throws {
        let folder = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let agents = Agents()
        let source = InMemoryConversationSource()
        let vm     = makeChat(with: agents, in: folder, source: source, pause: change == .neverAsked ? nil : Self.pause)
        if change == .hasPast { await source.appendMessage(in: vm.conversationID, text: "before") }
        if change == .notOffered { vm.composer.offeredProviders = [.claudeCode] }
        if change == .noFolder { vm.workingDirectoryProvider = { _ in folder.appending(path: "gone") } }
        vm.composer.typedDraft = "h"
        switch change {
        case .erased:          vm.composer.typedDraft = ""
        case .anotherProvider: vm.composer.selectModel(ModelSelection(provider: .claudeCode, model: "m"))
        case .anotherChat:     vm.openConversation(UUID())
        case .deleted:         vm.discardConversation(vm.conversationID)
        case .windowClosed:    vm.stopPreopening()
        case .neverAsked, .notOffered, .noFolder, .hasPast: break
        }
        try await Task.sleep(for: .milliseconds(150))
        #expect(agents.all.isEmpty)
    }

    @Test("A session that was opened for another agent or folder is not the message's", arguments: [true, false], [true, false])
    func leavesTheWrongSession(isUnderWay: Bool, changesFolder: Bool) async throws {
        let folder = try makeTempDir()
        let other  = try makeTempDir()
        defer { for used in [folder, other] { try? FileManager.default.removeItem(at: used) } }
        let gate   = AsyncGate()
        let agents = Agents(gate: gate)
        let vm     = makeChat(with: agents, in: folder)
        vm.composer.typedDraft = "hello"
        await gate.waitUntilEntered()
        if !isUnderWay {
            await gate.release()
            try await Task.sleep(for: .milliseconds(50))
        }
        if changesFolder {
            vm.workingDirectoryProvider = { _ in other }
        } else {
            vm.composer.selectModel(ModelSelection(provider: .claudeCode, model: "m"))
        }
        vm.sendOrQueue()
        #expect(await waitForSessions(2, of: agents))
        await gate.release()
        #expect(await waitUntil { !vm.composer.isAnswering })
        let answering = try #require(agents.all.last)
        #expect(answering.provider == (changesFolder ? .codex : .claudeCode))
        #expect(await answering.prompts.map(\.session) == [changesFolder ? "codex-2" : "claudeCode-1"])
        #expect(await answering.folders.last == (changesFolder ? other : folder).standardizedFileURL.path)
    }

    @Test("Signed out, typing asks once and says nothing; the message says where to sign in, and the next starts afresh")
    func asksToSignIn() async throws {
        let folder = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let agents = Agents(failure: .signInRequired(.codex))
        let source = InMemoryConversationSource()
        let vm     = makeChat(with: agents, in: folder, source: source)
        vm.composer.typedDraft = "h"
        #expect(await waitForSessions(1, of: agents))
        try await Task.sleep(for: .milliseconds(50))
        vm.composer.typedDraft = "hi"
        try await Task.sleep(for: Self.pause * 4)
        #expect(await agents.opened() == 1)
        #expect(await source.exportState().events.isEmpty)

        for count in 1...2 {
            vm.composer.typedDraft = "hi"
            vm.sendOrQueue()
            #expect(await waitUntil { !vm.composer.isAnswering })
            let failures = await source.exportState().events[vm.conversationID]?.filter { $0.type == .executionFailed } ?? []
            #expect(failures.count == count)
            #expect(failures.last?.detail == "Sign in to \(ModelProvider.codex.title) in Terminal, then send your message again.")
            #expect(failures.last?.suggestions == [TerminalCommandSuggestion(label: "Sign in", command: "codex login")])
        }
        // An agent may only look for the account when it starts.
        #expect(agents.all.count == 2)
    }

    @Test("An agent whose last message failed for want of a sign-in is not opened ahead in the next chat")
    func leavesTheSignedOutAlone() async throws {
        let folder = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let agents = Agents(failure: .signInRequired(.codex))
        let vm     = makeChat(with: agents, in: folder, pause: nil)
        vm.composer.typedDraft = "hi"
        vm.sendOrQueue()
        #expect(await waitUntil { !vm.composer.isAnswering })
        #expect(await agents.opened() == 1)

        vm.preopenDelay = Self.pause
        vm.openConversation(UUID())
        vm.composer.selectModel(ModelSelection(provider: .codex, model: "m"))
        vm.composer.typedDraft = "h"
        try await Task.sleep(for: .milliseconds(150))
        #expect(await agents.opened() == 1)
    }

    @Test("A server of the person's is opened ahead only when it is on, and its key is its own")
    func leavesUnsettledServersAlone() async {
        let registry = ProviderRegistry(profileStore: ProviderProfileStore(fileURL: nil), mcpStore: MCPServerStore(fileURL: nil))
        func canPreopen(_ kind: APIProfileKind, _ change: (inout CLIProxyConfiguration) -> Void) async -> Bool {
            var settings = CLIProxyConfiguration()
            settings.isEnabled     = true
            settings.baseURLString = kind.suggestedBaseURL
            change(&settings)
            await registry.setAPIProfile(settings, for: kind)
            return await registry.canPreopen(kind.provider)
        }
        #expect(await registry.canPreopen(.codex))
        #expect(await registry.canPreopen(.ollama) == false)
        #expect(await canPreopen(.ollama) { _ in })
        #expect(await canPreopen(.ollama) { $0.isEnabled = false } == false)
        #expect(await canPreopen(.ollama) { $0.keyOrigin = "https://elsewhere.example" } == false)
        #expect(await canPreopen(.openRouter) { _ in } == false)
        #expect(await canPreopen(.openRouter) { $0.keyOrigin = $0.endpoint?.origin })
    }

    // MARK: - Steers that wait for a card

    /// Whether the person leaves the steered message in its strip while the card is open.
    @Test("What an agent refused while its card was open is offered once more after the answer, and is in the chat once", arguments: [true, false])
    func offersASteerAgain(isKept: Bool) async throws {
        let folder    = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let bridge    = ProviderPermissionBridge()
        let source    = InMemoryConversationSource()
        let transport = ScriptedACPTransport { message, transport in
            func reply(_ id: Int, _ result: String) async {
                await transport.emitRaw(Data(#"{"jsonrpc":"2.0","id":\#(id),\#(result)}"#.utf8))
            }
            guard let id = message["id"]?.intValue else { return }
            let sent    = await transport.sentMessages()
            let prompts = sent.filter { $0["method"]?.stringValue == "session/prompt" }.compactMap { $0["id"]?.intValue }
            switch message["method"]?.stringValue {
            case "initialize":  await reply(id, #""result":{"protocolVersion":1}"#)
            case "session/new": await reply(id, #""result":{"sessionId":"live"}"#)
            case "session/prompt" where prompts.count == 1:
                await transport.emitRaw(Data(
                    #"{"jsonrpc":"2.0","id":77,"method":"session/request_permission","params":{"sessionId":"live","toolCall":{"toolCallId":"t","title":"ls","kind":"execute"},"options":[{"optionId":"yes","name":"Allow","kind":"allow_once"}]}}"#.utf8
                ))
            case "session/prompt":
                // As Antigravity does: no while it waits for the answer, and then the first prompt returns at once.
                guard sent.contains(where: { $0["method"] == nil && $0["id"]?.intValue == 77 }) else {
                    return await reply(id, #""error":{"code":-32603,"message":"Waiting for approval"}"#)
                }
                await reply(prompts[0], #""result":{"stopReason":"end_turn"}"#)
            default: break
            }
        }
        let vm = ConversationViewModel(
            conversationID  : UUID(),
            source          : source,
            workspace       : NoopWorkspaceOpening(),
            acpRegistry     : ProviderRegistry(
                profiles         : [.antigravity: ProviderProfile(provider: .antigravity, bridge: .acp, executable: "agy")],
                permissionHandler: bridge,
                profileStore     : ProviderProfileStore(fileURL: nil),
                mcpStore         : MCPServerStore(fileURL: nil),
                clientFactory    : { profile, handler, _ in
                    ACPClient(provider: profile.provider, transport: transport, permissionHandler: handler, steersByPrompting: true)
                }
            ),
            permissionBridge: bridge,
            permissionPolicy: ProviderPermissionPolicy(storageURL: nil)
        )
        vm.workingDirectoryProvider = { _ in folder }
        vm.takePermissionRequests()
        vm.composer.selectModel(ModelSelection(provider: .antigravity, model: ""))
        func prompts(_ text: String) async -> [Int] {
            await transport.sentMessages()
                .filter { $0["params"]?["prompt"]?.arrayValue?.first?["text"]?.stringValue == text }
                .compactMap { $0["id"]?.intValue }
        }
        func answer(_ id: Int) async {
            await transport.emitRaw(Data(#"{"jsonrpc":"2.0","id":\#(id),"result":{"stopReason":"end_turn"}}"#.utf8))
        }

        vm.composer.draft = "Go"
        vm.sendOrQueue()
        #expect(await waitUntil { vm.pendingPermission != nil })
        vm.composer.draft = "more"
        vm.steer()
        for _ in 0..<300 where await prompts("more").isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(vm.composer.waitingSteered.map(\.text) == ["more"])
        if !isKept { vm.composer.dropOutgoing(id: vm.composer.waitingSteered[0].id) }

        vm.respondToPermission(optionID: "yes")
        #expect(await waitUntil { vm.composer.waitingSteered.isEmpty })
        try await Task.sleep(for: .milliseconds(50))
        let offered = await prompts("more")
        #expect(offered.count == (isKept ? 2 : 1))
        #expect(vm.composer.isAnswering)
        await answer(isKept ? offered[1] : await prompts("Go")[0])
        #expect(await waitUntil { !vm.composer.isAnswering && vm.runningConversationIDs.isEmpty })
        #expect(await prompts("more").count == offered.count)
        #expect(await source.exportState().messages[vm.conversationID]?.map(\.text) == (isKept ? ["Go", "more"] : ["Go"]))
    }
}
#endif
