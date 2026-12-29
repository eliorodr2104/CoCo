import Foundation

/// Result of checking CLIProxyAPI liveness (`/healthz`), model discovery (`/v1/models`),
/// and optionally management API reachability.
nonisolated struct CLIProxyHealthReport: Sendable, Hashable {
    let isHealthy            : Bool
    let healthzReachable     : Bool
    let modelsCount          : Int?
    let latencyMs            : Int?
    let managementAPIVersion : CLIProxyManagementAPIVersion?
    let serverRoutingStrategy: String?
    let checkedAt            : Date
    let errorMessage         : String?
}
