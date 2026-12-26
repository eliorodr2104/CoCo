import Foundation

/// Normalized quota, usage, health, and reset state for a single CLIProxyAPI account.
nonisolated struct CLIProxyAccountLimits: Sendable, Hashable, Identifiable {

    enum Availability: Sendable, Hashable {
        case available
        case unavailable(reason: String)
        case authError(reason: String)
    }

    let id            : String
    let authIndex     : String
    let providerKey   : String
    let displayName   : String
    let email         : String?
    let plan          : String?
    let workspaceID   : String?
    let health        : CLIProxyAccountHealth
    /// Model IDs CLIProxyAPI routes to this account; `nil` means unknown/unreported.
    let routedModels  : [String]?
    let windows       : [CLIProxyQuotaWindow]
    let metrics       : [CLIProxyQuotaMetric]
    let availability  : Availability
    let checkedAt     : Date
    let lastGoodAt    : Date?
    let nextRetryAfter: Date?
    let successCount  : Int?
    let failedCount   : Int?
    let isStaleReading: Bool

    /// Whether this account is eligible to serve `modelID` (or any model when `modelID` is nil/empty).
    func appliesTo(modelID: String?) -> Bool {
        guard let routedModels,
              let modelID = modelID?.trimmingCharacters(in: .whitespacesAndNewlines),
              !modelID.isEmpty else {
            return true
        }
        let cleaned = modelID
            .replacingOccurrences(of: "[1m]", with: "", options: [.caseInsensitive])
        let base = cleaned.split(separator: "(").first.map(String.init) ?? cleaned
        return routedModels.contains { candidate in
            candidate.caseInsensitiveCompare(cleaned) == .orderedSame
                || candidate.caseInsensitiveCompare(base) == .orderedSame
        }
    }

    /// Primary rolling utilization fraction (prefers 5h/weekly/daily/monthly windows with explicit fraction).
    var primaryUsedFraction: Double? {
        let sorted = windows
            .filter { $0.usedFraction != nil }
            .sorted { $0.kind.sortOrder < $1.kind.sortOrder }
        return sorted.first?.usedFraction
    }

    var primaryRemainingFraction: Double? {
        guard let used = primaryUsedFraction else { return nil }
        return max(0, min(1, 1 - used))
    }

    var earliestResetAt: Date? {
        let candidates = windows.compactMap(\.resetsAt) + [nextRetryAfter, health.nextRecoveryDate].compactMap { $0 }
        return candidates.min()
    }
}
