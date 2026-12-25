import Foundation

/// Typed errors emitted by ACP transports, JSON-RPC clients, and provider lifecycle operations.
nonisolated enum ProviderError: Error, Sendable, Equatable, LocalizedError {

    case executableNotFound(String)
    case processNotRunning
    case invalidResponse(String)
    /// Something is missing on this side, so nothing was asked of the agent. The text stands on its own.
    case notReady(String)
    case rpcError(code: Int, message: String)
    case cancelled
    case transportFailed(String)
    case timeout(method: String)
    case encodingFailed(String)
    case unsupportedProvider(ModelProvider)
    /// The agent works, and nobody is signed in to it.
    case signInRequired(ModelProvider)

    /// The code of a failure a command line tool reported by itself.
    static let toolFailure = -1
    /// The code an ACP agent refuses with until somebody signs in.
    static let authRequired = -32000

    var errorDescription: String? {
        switch self {
        case .executableNotFound(let name):
            "Executable not found: \(name)"
        case .processNotRunning:
            "Agent process is not running."
        case .invalidResponse(let detail):
            "Invalid ACP response: \(detail)"
        case .notReady(let detail):
            detail
        case .rpcError(Self.toolFailure, let message):
            // A command line tool's own words; it speaks no ACP.
            message
        case .rpcError(let code, let message):
            "ACP error (\(code)): \(message)"
        case .cancelled:
            "ACP operation cancelled."
        case .transportFailed(let detail):
            "ACP transport failed: \(detail)"
        case .timeout(let method):
            "ACP request timed out: \(method)"
        case .encodingFailed(let detail):
            "ACP encoding failed: \(detail)"
        case .unsupportedProvider(let provider):
            "No ACP agent configured for \(provider.title)."
        case .signInRequired(let provider):
            "You need to sign in to \(provider.title)."
        }
    }
}
