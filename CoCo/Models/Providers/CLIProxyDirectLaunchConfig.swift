import Foundation

/// Non-secret runtime configuration handed to `CLIProxyDirectClient` when starting a direct HTTP session.
/// API keys are never stored here; only Keychain reference strings are kept and resolved immediately before dispatch.
nonisolated struct CLIProxyDirectLaunchConfig: Sendable, Hashable, Codable {

    nonisolated struct Account: Sendable, Hashable, Codable, Identifiable {
        let id             : String
        let label          : String
        let baseURLString  : String
        let origin         : String
        let keyRef         : String?
        let isEnabled      : Bool
        let weight         : Int
        let pinnedAuthIndex: String?

        var endpoint: CLIProxyEndpoint? {
            try? CLIProxyEndpoint(baseURLString)
        }
    }

    let accounts             : [Account]
    let routingStrategy      : CLIProxyRoutingStrategy
    let fixedAccountID       : String?
    let prefersStreaming     : Bool
    let requestTimeoutSeconds: Double
    let maxRetryAttempts     : Int
}
