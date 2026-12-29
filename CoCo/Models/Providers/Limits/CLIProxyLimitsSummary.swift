import Foundation

/// Aggregated summary across all CLIProxyAPI accounts. Numeric totals remain `nil` when upstream
/// did not report them so unknown values are never displayed as zero.
nonisolated struct CLIProxyLimitsSummary: Sendable, Hashable {

    nonisolated struct PooledWindow: Sendable, Hashable, Identifiable {
        let id                   : String
        let kind                 : CLIProxyQuotaWindow.WindowKind
        let label                : String
        let accountCount         : Int
        let usedFraction         : Double
        let remainingFraction    : Double
        let windowDurationMinutes: Int?
        let earliestResetAt      : Date?
    }

    let totalAccounts                : Int
    let usableAccounts               : Int
    let rateLimitedAccounts          : Int
    let quotaExhaustedAccounts       : Int
    let authenticationFailureAccounts: Int
    let temporarilyUnavailableAccounts: Int
    let disabledAccounts             : Int
    let unknownErrorAccounts         : Int
    let waitingForResetAccounts      : Int
    let earliestResetAt              : Date?
    /// Mean remaining fraction (`0...1`) across accounts reporting a rolling quota window.
    let availableCapacityFraction    : Double?
    let remainingRequests            : Double?
    let totalRequests                : Double?
    let remainingTokens              : Double?
    let totalTokens                  : Double?
    let pooledWindows                : [PooledWindow]
}
