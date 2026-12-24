import Foundation

/// High-level client contract for a single ACP provider connection.
nonisolated protocol ACPClientProtocol: Sendable {

    var provider: ModelProvider { get }
    var updates : AsyncStream<ACPSessionUpdate> { get }

    func connectionState() async -> ACPConnectionState
    func connect() async throws(ACPError)
    func disconnect() async

    func newSession(
        cwd       : String,
        mcpServers: [MCPServerConfig]
    ) async throws(ACPError) -> String

    func sessionOptions(sessionID: String) async -> ACPSessionOptions

    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ACPError)

    /// Returns why the turn ended. Whether it returns or throws, `.turnCompleted` is by then the last of the turn's
    /// `updates`, so whoever reads them knows when it has them all.
    @discardableResult
    func prompt(
        sessionID: String,
        blocks   : [ACPContentBlock]
    ) async throws(ACPError) -> String

    func cancel(sessionID: String) async throws(ACPError)

    func respondToPermission(
        requestID: ACPRequestID,
        optionID : String?
    ) async throws(ACPError)

    /// Returns the durable remote session identifier associated with a local/runtime `sessionID`,
    /// or `nil` when the backend has not yet established a remote session.
    func remoteSessionID(for sessionID: String) async -> String?

    /// What the agent reported about the session's last turn, or `nil` when it reported nothing.
    func lastTurnUsage(for sessionID: String) async -> TurnUsage?
}

nonisolated extension ACPClientProtocol {

    func sessionOptions(sessionID: String) async -> ACPSessionOptions {
        .providerDefault
    }

    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ACPError) {}

    func remoteSessionID(for sessionID: String) async -> String? {
        nil
    }

    func lastTurnUsage(for sessionID: String) async -> TurnUsage? {
        nil
    }
}
