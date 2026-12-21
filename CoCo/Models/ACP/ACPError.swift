import Foundation

/// Typed errors emitted by ACP transports, JSON-RPC clients, and provider lifecycle operations.
nonisolated enum ACPError: Error, Sendable, Equatable, LocalizedError {

    case executableNotFound(String)
    case processNotRunning
    case invalidResponse(String)
    case rpcError(code: Int, message: String)
    case cancelled
    case transportFailed(String)
    case timeout(method: String)
    case encodingFailed(String)
    case unsupportedProvider(ModelProvider)

    var errorDescription: String? {
        switch self {
        case .executableNotFound(let name):
            "Executable not found: \(name)"
        case .processNotRunning:
            "Agent process is not running."
        case .invalidResponse(let detail):
            "Invalid ACP response: \(detail)"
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
        }
    }
}
