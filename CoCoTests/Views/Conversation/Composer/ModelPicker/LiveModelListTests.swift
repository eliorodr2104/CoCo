#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// The models of the picker, from the agent to the composer.
@MainActor
@Suite("Live model list")
struct LiveModelListTests {

    /// Knows its models as Codex does, as it connects, or as the others do, once a session is open.
    private actor Agent: ProviderClientProtocol {

        let provider: ModelProvider
        let updates : AsyncStream<ProviderSessionUpdate>

        private let continuation: AsyncStream<ProviderSessionUpdate>.Continuation
        private let models      : [ModelInfo]
        private let current     : String?
        private let failure     : ProviderError?
        private let hangs       : Bool
        private var opening     : CheckedContinuation<Void, Never>?
        private var state       = ProviderConnectionState.disconnected

        private(set) var folders: [String] = []

        init(_ provider: ModelProvider, models: [ModelInfo], current: String?, failure: ProviderError?, hangs: Bool) {
            self.provider = provider
            self.models   = models
            self.current  = current
            self.failure  = failure
            self.hangs    = hangs
            (updates, continuation) = AsyncStream.makeStream()
        }

        func connectionState() async -> ProviderConnectionState { state }
        func connect() async throws(ProviderError) { state = .ready(agentName: "Agent", capabilities: ProviderCapabilities()) }
        func disconnect() async {
            state = .disconnected
            opening?.resume()
            opening = nil
            continuation.finish()
        }
        func cancel(sessionID: String) async throws(ProviderError) {}
        func remoteSessionID(for sessionID: String) async -> String? { sessionID }
        func prompt(sessionID: String, blocks: [ProviderContentBlock]) async throws(ProviderError) -> String { "end_turn" }

        func newSession(cwd: String, mcpServers: [MCPServerConfig]) async throws(ProviderError) -> String {
            folders.append(cwd)
            if let failure { throw failure }
            if hangs {
                await withCheckedContinuation { opening = $0 }
                throw .cancelled
            }
            return "s"
        }

        func sessionOptions(sessionID: String) async -> ProviderSessionOptions {
            ProviderSessionOptions(modelID: current, availableModels: models, advertisesDynamicOptions: true)
        }
    }

    /// The agents that were started, in order.
    private nonisolated final class Agents: Sendable {

        private let started = Mutex<[Agent]>([])
        private let answer  : Mutex<(models: [ModelInfo], failure: ProviderError?)>
        private let current : String?
        private let hangs   : Bool

        var all: [Agent] { started.withLock { $0 } }

        init(_ models: [ModelInfo] = LiveModelListTests.live, current: String? = nil, failure: ProviderError? = nil, hangs: Bool = false) {
            answer       = Mutex((models, failure))
            self.current = current
            self.hangs   = hangs
        }

        func answer(_ models: [ModelInfo], failure: ProviderError? = nil) {
            answer.withLock { $0 = (models, failure) }
        }

        func start(_ provider: ModelProvider) -> Agent {
            let answer = answer.withLock { $0 }
            let agent  = Agent(provider, models: answer.models, current: current, failure: answer.failure, hangs: hangs)
            started.withLock { $0.append(agent) }
            return agent
        }
    }

    private nonisolated static let live = [
        ModelInfo(id: "gpt-6-astra", efforts: [.low, .ultra]),
        ModelInfo(id: "gpt-6-mini", efforts: []),
    ]

    private func registry(_ agents: Agents, bridge: ProviderProfile.BridgeKind = .acp) -> ProviderRegistry {
        ProviderRegistry(
            profiles     : [.codex: ProviderProfile(provider: .codex, bridge: bridge, executable: "codex")],
            profileStore : ProviderProfileStore(fileURL: nil),
            mcpStore     : MCPServerStore(fileURL: nil),
            clientFactory: { profile, _, _ in agents.start(profile.provider) }
        )
    }

    private func makeChat(_ agents: Agents) -> ConversationViewModel {
        let chat = ConversationViewModel(
            conversationID: UUID(),
            source        : InMemoryConversationSource(),
            workspace     : ConversationTurnIsolationTests.NoopWorkspaceOpening(),
            acpRegistry   : registry(agents)
        )
        chat.composer.offeredProviders = [.codex, .cliProxy]
        chat.composer.selectModel(ModelSelection(provider: .codex, model: ""))
        return chat
    }

    private func waitUntil(_ isTrue: () -> Bool) async -> Bool {
        for _ in 0..<300 {
            if isTrue() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    private func shown(in composer: ComposerViewModel) async -> [String] {
        await ComposerModelBrowser.listing(composer.modelBrowserSources).models(of: .codex).map(\.selection.model)
    }

    @Test("Looking at an agent in the picker shows its own models before any message, and asks it once")
    func asksBeforeAMessage() async {
        let agents   = Agents()
        let chat     = makeChat(agents)
        let composer = chat.composer
        #expect(await shown(in: composer).isEmpty)

        composer.wantModels(of: .codex)
        composer.wantModels(of: .codex)
        // Shown as loading, not as a list of one.
        #expect(composer.modelBrowserSources.waiting == [.codex])
        #expect(await waitUntil { composer.waitingProviders.isEmpty })
        #expect(await shown(in: composer) == ["gpt-6-astra", "gpt-6-mini"])
        #expect(composer.catalogueErrorByProvider.isEmpty)
        composer.wantModels(of: .codex)
        #expect(agents.all.count == 1)

        // Until it is told to.
        agents.answer([ModelInfo(id: "gpt-7", efforts: [])])
        composer.wantModels(of: .codex, again: true)
        #expect(await waitUntil { composer.waitingProviders.isEmpty })
        #expect(await shown(in: composer) == ["gpt-7"])
        #expect(agents.all.count == 2)
        #expect(chat.snapshotSessionBindings().isEmpty)
    }

    @Test("An agent that cannot tell its models leaves those CoCo knows, says why, and is asked at the next look")
    func failure() async {
        let agents   = Agents([], failure: .timeout(method: "session/new"))
        let chat     = makeChat(agents)
        let composer = chat.composer
        composer.wantModels(of: .codex)
        #expect(await waitUntil { composer.waitingProviders.isEmpty })
        #expect(await shown(in: composer).isEmpty)
        #expect(composer.catalogueErrorByProvider[.codex]?.hasPrefix("Could not load the models. ") == true)

        agents.answer(Self.live)
        composer.wantModels(of: .codex)
        #expect(composer.catalogueErrorByProvider.isEmpty)
        #expect(await waitUntil { composer.waitingProviders.isEmpty })
        #expect(await shown(in: composer).count == 2)
    }

    @Test("A new chat gets the model its agent is on, or else the first, with nothing saved for it nor started again", arguments: [nil, "gpt-6-mini"])
    func preselects(current: String?) async {
        let agents = Agents(current: current)
        let chat   = makeChat(agents)
        var saves  = 0
        chat.onDraftsChanged = { saves += 1 }
        chat.composer.wantModels(of: .codex)
        #expect(await waitUntil { chat.composer.waitingProviders.isEmpty })
        // The first tells of low and ultra, and the last is where it starts.
        let given = current.map { ModelSelection(provider: .codex, model: $0) } ?? ModelSelection(provider: .codex, model: "gpt-6-astra", effort: .ultra)
        #expect(chat.composer.modelSelection == given)
        #expect(saves == 0 && agents.all.count == 1)

        // The next one has it from the start.
        chat.openConversation(UUID())
        #expect(chat.composer.modelSelection == given)
        #expect(agents.all.count == 1)
    }

    @Test("An agent that tells of no model is said to, is not asked at each look, and is when it is told to")
    func silent() async {
        let agents   = Agents([])
        let chat     = makeChat(agents)
        let composer = chat.composer
        let state    = { composer.modelBrowserSources.state(of: .codex) }
        composer.wantModels(of: .codex)
        #expect(state() == .loading)
        #expect(await waitUntil { composer.waitingProviders.isEmpty })
        #expect(state() == .empty("No models reported. Try Reload or check sign-in in Settings."))
        // The chat goes on without a model.
        #expect(await shown(in: composer).isEmpty)
        #expect(composer.modelSelection == ModelSelection(provider: .codex, model: ""))
        composer.wantModels(of: .codex)
        #expect(agents.all.count == 1 && state() != .loading)

        agents.answer([], failure: .timeout(method: "session/new"))
        composer.wantModels(of: .codex, again: true)
        #expect(state() == .loading)
        #expect(await waitUntil { composer.waitingProviders.isEmpty })
        #expect(state() == .failed("Could not load the models. ACP request timed out: session/new"))

        // A session said that it knew of none, which is older than the list.
        composer.applyLiveSessionOptions(ProviderSessionOptions(advertisesDynamicOptions: true), for: .codex)
        agents.answer(Self.live)
        composer.wantModels(of: .codex, again: true)
        #expect(await waitUntil { composer.waitingProviders.isEmpty })
        #expect(state() == .listed)
        #expect(await shown(in: composer) == ["gpt-6-astra", "gpt-6-mini"])

        // Nor does it go on saying so once there are some, whoever told them.
        composer.showModels([], of: .codex)
        #expect(state() != .listed)
        composer.showModels(Self.live, of: .codex)
        #expect(state() == .listed)
    }

    @Test("Neither an API profile nor an agent nobody is signed in to is asked")
    func notAsked() async {
        let agents   = Agents()
        let chat     = makeChat(agents)
        chat.composer.wantModels(of: .cliProxy)
        chat.composer.wantModels(of: .cliProxy, again: true)
        chat.composer.wantModels(of: .claudeCode)
        #expect(chat.composer.waitingProviders.isEmpty)
        try? await Task.sleep(for: .milliseconds(30))
        #expect(agents.all.isEmpty)
    }

    @Test("A session opened while the first message is typed tells its models too")
    func preopened() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "coco-models-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let agents = Agents()
        let chat   = makeChat(agents)
        chat.workingDirectoryProvider = { _ in folder }
        chat.preopenDelay = .milliseconds(10)
        chat.composer.typedDraft = "hello"
        #expect(await waitUntil { chat.composer.listedProviders == [.codex] })
        #expect(await shown(in: chat.composer) == ["gpt-6-astra", "gpt-6-mini"])
        chat.composer.wantModels(of: .codex)
        #expect(agents.all.count == 1)
    }

    @Test("Codex tells its models as it connects, the others in a session outside of any project", arguments: [ProviderProfile.BridgeKind.codexCLI, .acp])
    func registryLists(bridge: ProviderProfile.BridgeKind) async throws {
        let agents   = Agents()
        let registry = registry(agents, bridge: bridge)
        let shared   = try await registry.connect(provider: .codex)
        #expect(try await registry.listModels(of: .codex).availableModels == Self.live)

        let asked = try #require(agents.all.last)
        #expect(agents.all.count == 2)
        #expect(await asked.folders == (bridge == .codexCLI ? [] : [FileManager.default.temporaryDirectory.path(percentEncoded: false)]))
        for _ in 0..<100 where await asked.connectionState().isReady { try await Task.sleep(for: .milliseconds(10)) }
        #expect(await !asked.connectionState().isReady)
        // The one the chats are with is left alone.
        #expect(await shared.connectionState().isReady)
    }

    @Test("One that never answers is given up on")
    func givesUp() async {
        let registry = registry(Agents(hangs: true))
        let error    = await #expect(throws: ProviderError.self) {
            try await registry.listModels(of: .codex, within: .milliseconds(50))
        }
        #expect(error?.localizedDescription == ProviderError.timeout(method: "model list").localizedDescription)
    }

    @Test("Choosing a model that has efforts leaves the picker open for them, and the button tells the same")
    func staysOpen() {
        let composer = ComposerViewModel(recipient: "CoCo")
        composer.isBrowsingModels = true
        composer.selectModel(ModelSelection(provider: .codex, model: "a", effort: .low), closes: false)
        #expect(composer.isBrowsingModels && composer.modelSelection.effort == .low)
        #expect(composer.modelBrowserSources.selection == composer.modelSelection)
        composer.selectModel(composer.modelSelection)
        #expect(!composer.isBrowsingModels)
    }
}
#endif
