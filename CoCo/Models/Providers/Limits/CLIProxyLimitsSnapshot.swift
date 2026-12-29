import Foundation

/// A point-in-time snapshot of CLIProxyAPI account limits retrieved directly from the management API.
nonisolated struct CLIProxyLimitsSnapshot: Sendable, Hashable {

    enum Freshness: Sendable, Hashable {
        case current
        case stale(age: TimeInterval, reason: String?)
        case unavailable(reason: String)
    }

    let endpointOrigin       : String
    let managementVersion    : CLIProxyManagementAPIVersion?
    let serverRoutingStrategy: String?
    let accounts             : [CLIProxyAccountLimits]
    let summary              : CLIProxyLimitsSummary
    let fetchedAt            : Date
    let error                : String?
    let isAuthError          : Bool
    /// What `error` tells in words.
    let cause                : CLIProxyError?

    init(
        endpointOrigin       : String,
        managementVersion    : CLIProxyManagementAPIVersion?,
        serverRoutingStrategy: String?,
        accounts             : [CLIProxyAccountLimits],
        summary              : CLIProxyLimitsSummary,
        fetchedAt            : Date,
        error                : String? = nil,
        isAuthError          : Bool = false,
        cause                : CLIProxyError? = nil
    ) {
        self.endpointOrigin        = endpointOrigin
        self.managementVersion     = managementVersion
        self.serverRoutingStrategy = serverRoutingStrategy
        self.accounts              = accounts
        self.summary               = summary
        self.fetchedAt             = fetchedAt
        self.error                 = error
        self.isAuthError           = isAuthError
        self.cause                 = cause
    }

    func freshness(at now: Date = .now, maxAge: TimeInterval = 15 * 60) -> Freshness {
        if let error, accounts.isEmpty {
            return .unavailable(reason: error)
        }
        let age = max(0, now.timeIntervalSince(fetchedAt))
        if let error {
            return .stale(age: age, reason: error)
        }
        if accounts.contains(where: \.isStaleReading) {
            return .stale(age: age, reason: "One or more accounts failed to refresh; showing last known values.")
        }
        if age > maxAge {
            return .stale(age: age, reason: nil)
        }
        return .current
    }
}
