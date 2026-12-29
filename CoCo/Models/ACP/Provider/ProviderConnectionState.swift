import Foundation

/// Lifecycle state of a single ACP provider connection.
nonisolated enum ProviderConnectionState: Sendable, Hashable {

    case disconnected
    case starting
    case initializing
    case ready(agentName: String?, capabilities: ProviderCapabilities)
    case failed(reason: String)

    var isReady: Bool {
        if case .ready = self { true } else { false }
    }
}
