#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Conversation model discovery")
struct ConversationModelDiscoveryTests {

    actor DiscoveryClient: ProviderClientProtocol {
        let provider: ModelProvider = .codex
        let updates: AsyncStream<ProviderSessionUpdate> = AsyncStream { continuation in
            continuation.finish()
        }
        let options: ProviderSessionOptions
        let connectError: ProviderError?
        private var sessions = 0
        private var optionsReads = 0

        init(options: ProviderSessionOptions = .providerDefault, connectError: ProviderError? = nil) {
            self.options = options
            self.connectError = connectError
        }

        func connectionState() async -> ProviderConnectionState { .ready(agentName: "Discovery", capabilities: .init()) }
        func connect() async throws(ProviderError) {
            if let connectError { throw connectError }
        }
        func disconnect() async {}
        func newSession(cwd: String, mcpServers: [MCPServerConfig]) async throws(ProviderError) -> String {
            sessions += 1
            return "discovery-\(sessions)"
        }
        func sessionOptions(sessionID: String) async -> ProviderSessionOptions {
            optionsReads += 1
            return options
        }
        func prompt(sessionID: String, blocks: [ProviderContentBlock]) async throws(ProviderError) -> String { "end_turn" }
        func cancel(sessionID: String) async throws(ProviderError) {}
        func respondToPermission(requestID: ACPRequestID, optionID: String?) async throws(ProviderError) {}
        func sessionCount() -> Int { sessions }
        func optionsReadCount() -> Int { optionsReads }
    }

    private let options = ProviderSessionOptions(
        modelID: "live-codex",
        availableModels: [ModelInfo(id: "live-codex", title: "Live Codex", efforts: [.medium])],
        advertisesDynamicOptions: true
    )

    private func conversation(
        client: DiscoveryClient,
        discovered: ((ModelProvider, [ModelInfo]) -> Void)? = nil
    ) -> ConversationViewModel {
        let bridge = ProviderPermissionBridge()
        let registry = ProviderRegistry(
            profiles: [.codex: ProviderProfile(provider: .codex, bridge: .codexCLI, executable: "codex")],
            permissionHandler: bridge,
            clientFactory: { _, _, _ in client }
        )
        let vm = ConversationViewModel(
            conversationID: UUID(),
            source: InMemoryConversationSource(),
            workspace: ConversationTurnIsolationTests.NoopWorkspaceOpening(),
            acpRegistry: registry,
            permissionBridge: bridge
        )
        vm.onModelsDiscovered = discovered
        return vm
    }

    private func waitUntil(_ predicate: @escaping () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(2)
        while ContinuousClock.now < deadline {
            if predicate() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return predicate()
    }

    @Test("Refresh discovers models before a turn and clears waiting state")
    func refreshesBeforeTurn() async {
        var callback: [ModelProvider: [ModelInfo]] = [:]
        let vm = conversation(client: DiscoveryClient(options: options)) { provider, models in
            callback[provider] = models
        }
        await vm.refreshModels(for: .codex)
        #expect(vm.composer.catalogues[.codex]?.map(\.id) == ["live-codex"])
        #expect(vm.composer.effectiveCatalogues[.codex]?.map(\.id) == ["live-codex"])
        #expect(vm.composer.waitingProviders.isEmpty)
        #expect(callback[.codex]?.map(\.id) == ["live-codex"])
        #expect(vm.transcript.isEmpty)
    }

    @Test("Executable absence is ignored while actionable errors are surfaced", arguments: [
        ProviderError.executableNotFound("codex"),
        ProviderError.signInRequired(.codex),
        ProviderError.notReady("Configure Codex first")
    ])
    func refreshErrorHandling(error: ProviderError) async {
        let vm = conversation(client: DiscoveryClient(connectError: error))
        await vm.refreshModels(for: .codex)
        if case .executableNotFound = error {
            #expect(vm.composer.catalogueErrorByProvider[.codex] == nil)
        } else {
            #expect(vm.composer.catalogueErrorByProvider[.codex] != nil)
        }
    }

    @Test("Discovery is deduplicated and can be forced or invalidated")
    func deduplicatesAndInvalidates() async {
        let client = DiscoveryClient(options: options)
        let vm = conversation(client: client)
        await vm.refreshModels(for: .codex)
        await vm.refreshModels(for: .codex)
        #expect(await client.optionsReadCount() == 1)
        #expect(await client.sessionCount() == 0)
        await vm.refreshModels(for: .codex, force: true)
        #expect(await client.optionsReadCount() == 2)
        vm.invalidateModelDiscovery(for: [.codex])
        await vm.refreshModels(for: .codex)
        #expect(await client.optionsReadCount() == 3)
        #expect(await client.sessionCount() == 0)
    }

    @Test("Preopening applies session options and reports discovered models")
    func preopenAppliesOptions() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("coco-discovery-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var callback = 0
        let vm = conversation(client: DiscoveryClient(options: options)) { _, models in
            if models.map(\.id) == ["live-codex"] { callback += 1 }
        }
        vm.workingDirectoryProvider = { _ in folder }
        vm.preopenDelay = .milliseconds(1)
        vm.composer.typedDraft = "prepare this"
        #expect(await waitUntil { vm.composer.liveOptionsByProvider[.codex] == options })
        #expect(callback == 1)
    }
}
#endif
