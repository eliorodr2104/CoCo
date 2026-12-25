import Foundation

/// High-level client contract for a single ACP provider connection.
nonisolated protocol ProviderClientProtocol: Sendable {

    var provider: ModelProvider { get }
    var updates : AsyncStream<ProviderSessionUpdate> { get }

    func connectionState() async -> ProviderConnectionState
    func connect() async throws(ProviderError)
    func disconnect() async

    func newSession(
        cwd       : String,
        mcpServers: [MCPServerConfig]
    ) async throws(ProviderError) -> String

    /// Opens the session a chat goes on in. What cannot be picked up again is begun anew, and the answer says so.
    func openSession(
        cwd        : String,
        mcpServers : [MCPServerConfig],
        from origin: SessionOrigin
    ) async throws(ProviderError) -> OpenedSession

    func sessionOptions(sessionID: String) async -> ProviderSessionOptions

    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ProviderError)

    /// Returns why the turn ended. Whether it returns or throws, `.turnCompleted` is by then the last of the turn's
    /// `updates`, so whoever reads them knows when it has them all.
    @discardableResult
    func prompt(
        sessionID: String,
        blocks   : [ProviderContentBlock]
    ) async throws(ProviderError) -> String

    /// Adds `blocks` to the turn under way, whose `prompt` then returns only once they were dealt with too. False when
    /// the agent did not take them: they are still the caller's to send.
    func steer(
        sessionID: String,
        blocks   : [ProviderContentBlock]
    ) async -> Bool

    func cancel(sessionID: String) async throws(ProviderError)

    /// Returns the durable remote session identifier associated with a local/runtime `sessionID`,
    /// or `nil` when the backend has not yet established a remote session.
    func remoteSessionID(for sessionID: String) async -> String?

    /// What the agent reported about the session's last turn, or `nil` when it reported nothing.
    func lastTurnUsage(for sessionID: String) async -> TurnUsage?
}

nonisolated extension ProviderClientProtocol {

    func openSession(
        cwd        : String,
        mcpServers : [MCPServerConfig],
        from origin: SessionOrigin
    ) async throws(ProviderError) -> OpenedSession {
        OpenedSession(id: try await newSession(cwd: cwd, mcpServers: mcpServers), remembers: false)
    }

    func steer(
        sessionID: String,
        blocks   : [ProviderContentBlock]
    ) async -> Bool {
        false
    }

    func sessionOptions(sessionID: String) async -> ProviderSessionOptions {
        .providerDefault
    }

    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ProviderError) {}

    func remoteSessionID(for sessionID: String) async -> String? {
        nil
    }

    func lastTurnUsage(for sessionID: String) async -> TurnUsage? {
        nil
    }
}
