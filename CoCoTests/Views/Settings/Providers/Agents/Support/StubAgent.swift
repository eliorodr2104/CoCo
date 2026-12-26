#if os(macOS)
@testable import CoCo

/// An agent that starts nothing: it answers, or refuses to open a session with `failure`.
actor StubAgent: ProviderClientProtocol {

    nonisolated let provider: ModelProvider
    nonisolated let updates = AsyncStream<ProviderSessionUpdate> { $0.finish() }

    private let failure: ProviderError?
    private var state = ProviderConnectionState.disconnected

    init(_ provider: ModelProvider, failure: ProviderError? = nil) {
        self.provider = provider
        self.failure  = failure
    }

    func connectionState() async -> ProviderConnectionState { state }
    func connect() async throws(ProviderError) { state = .ready(agentName: nil, capabilities: ProviderCapabilities()) }
    func disconnect() async { state = .disconnected }
    func cancel(sessionID: String) async throws(ProviderError) {}

    func newSession(cwd: String, mcpServers: [MCPServerConfig]) async throws(ProviderError) -> String {
        if let failure { throw failure }
        return "session"
    }

    func prompt(sessionID: String, blocks: [ProviderContentBlock]) async throws(ProviderError) -> String { "end_turn" }
}
#endif
