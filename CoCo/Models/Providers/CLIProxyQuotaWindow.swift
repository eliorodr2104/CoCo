import Foundation

/// A single normalized quota or rate-limit window reported directly by CLIProxyAPI or an upstream provider.
/// Missing values stay `nil` rather than being estimated or inferred.
nonisolated struct CLIProxyQuotaWindow: Sendable, Hashable, Identifiable {

    enum WindowKind: String, Sendable, Hashable, CaseIterable {
        case fiveHour
        case daily
        case weekly
        case monthly
        case perModel
        case other

        var sortOrder: Int {
            switch self {
            case .fiveHour: 0
            case .daily:    1
            case .weekly:   2
            case .monthly:  3
            case .perModel: 4
            case .other:    5
            }
        }
    }

    enum QuotaUnit: Sendable, Hashable {
        case requests
        case tokens
        case credits
        case currency(String)
    }

    let id                   : String
    let kind                 : WindowKind
    let label                : String
    /// Non-empty when this window applies only to specific model IDs.
    let modelIDs             : [String]
    /// `0...1` (may exceed `1` when overage is permitted).
    let usedFraction         : Double?
    /// `0...1` when known.
    let remainingFraction    : Double?
    let usedCount            : Double?
    let remainingCount       : Double?
    let totalCount           : Double?
    let unit                 : QuotaUnit?
    let windowDurationMinutes: Int?
    let resetsAt             : Date?
    let overageAllowed       : Bool

    init(
        id                   : String,
        kind                 : WindowKind,
        label                : String,
        modelIDs             : [String] = [],
        usedFraction         : Double? = nil,
        remainingFraction    : Double? = nil,
        usedCount            : Double? = nil,
        remainingCount       : Double? = nil,
        totalCount           : Double? = nil,
        unit                 : QuotaUnit? = nil,
        windowDurationMinutes: Int? = nil,
        resetsAt             : Date? = nil,
        overageAllowed       : Bool = false
    ) {
        self.id                    = id
        self.kind                  = kind
        self.label                 = label
        self.modelIDs              = modelIDs
        self.usedCount             = usedCount
        self.remainingCount        = remainingCount
        self.totalCount            = totalCount
        self.unit                  = unit
        self.windowDurationMinutes = windowDurationMinutes
        self.resetsAt              = resetsAt
        self.overageAllowed        = overageAllowed

        let resolvedUsed: Double? = {
            if let usedFraction, usedFraction.isFinite {
                return max(0, usedFraction)
            }
            if let remainingFraction, remainingFraction.isFinite {
                return max(0, 1 - remainingFraction)
            }
            if let usedCount, let totalCount, usedCount.isFinite, totalCount.isFinite, totalCount > 0 {
                return max(0, usedCount / totalCount)
            }
            if let remainingCount, let totalCount, remainingCount.isFinite, totalCount.isFinite, totalCount > 0 {
                return max(0, 1 - (remainingCount / totalCount))
            }
            return nil
        }()

        let resolvedRemaining: Double? = {
            if let remainingFraction, remainingFraction.isFinite {
                return max(0, min(1, remainingFraction))
            }
            if let resolvedUsed {
                return max(0, min(1, 1 - resolvedUsed))
            }
            return nil
        }()

        self.usedFraction      = resolvedUsed
        self.remainingFraction = resolvedRemaining
    }

    func isExhausted(at now: Date = .now) -> Bool {
        guard !overageAllowed else { return false }
        if let resetsAt, resetsAt <= now { return false }
        if let usedFraction, usedFraction >= 1 { return true }
        if let remainingCount, let totalCount, totalCount > 0, remainingCount <= 0 { return true }
        return false
    }

    func appliesTo(modelID: String?) -> Bool {
        guard !modelIDs.isEmpty,
              let modelID = modelID?.trimmingCharacters(in: .whitespacesAndNewlines),
              !modelID.isEmpty else {
            return true
        }
        let normalized = modelID.lowercased()
        return modelIDs.contains { candidate in
            let target = candidate.lowercased()
            return normalized == target || normalized.hasPrefix(target + "(") || normalized.contains(target)
        }
    }
}
