import Foundation

/// Non-secret runtime configuration handed to `CLIProxyDirectClient` when starting a direct HTTP session.
/// API keys are never stored here; only Keychain reference strings are kept and resolved immediately before dispatch.
nonisolated struct CLIProxyDirectLaunchConfig: Sendable, Hashable, Codable {

    nonisolated struct Account: Sendable, Hashable, Codable, Identifiable {
        let id           : String
        let label        : String
        let baseURLString: String
        let keyRef       : String?
        let isEnabled    : Bool

        var endpoint: CLIProxyEndpoint? {
            try? CLIProxyEndpoint(baseURLString)
        }
    }

    var accounts             : [Account] = []
    var routingStrategy      = CLIProxyRoutingStrategy.sessionAffinity
    var fixedAccountID       : String?
    var prefersStreaming     = true
    var requestTimeoutSeconds: Double = 120
    var maxRetryAttempts     = 2
}
