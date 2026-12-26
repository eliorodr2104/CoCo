import Foundation

/// Observable availability state of a CLIProxyAPI account or credential slot.
nonisolated enum CLIProxyAccountHealth: Sendable, Hashable {

    enum Category: String, Sendable, Hashable, CaseIterable {
        case healthy
        case temporarilyUnavailable
        case authenticationFailure
        case quotaExhausted
        case rateLimited
        case disabled
        case unknownError
    }

    case healthy
    case temporarilyUnavailable(retryAfter: Date?, reason: String?)
    case authenticationFailure(reason: String?)
    case quotaExhausted(resetsAt: Date?, reason: String?)
    case rateLimited(retryAfter: Date?, reason: String?)
    case disabled
    case unknownError(reason: String?)

    var category: Category {
        switch self {
        case .healthy:                .healthy
        case .temporarilyUnavailable: .temporarilyUnavailable
        case .authenticationFailure:  .authenticationFailure
        case .quotaExhausted:         .quotaExhausted
        case .rateLimited:            .rateLimited
        case .disabled:               .disabled
        case .unknownError:           .unknownError
        }
    }

    var title: String {
        switch self {
        case .healthy:                "Healthy"
        case .temporarilyUnavailable: "Temporarily unavailable"
        case .authenticationFailure:  "Auth failure"
        case .quotaExhausted:         "Quota exhausted"
        case .rateLimited:            "Rate limited"
        case .disabled:               "Disabled"
        case .unknownError:           "Unknown error"
        }
    }

    var reason: String? {
        switch self {
        case .healthy, .disabled:
            nil
        case .temporarilyUnavailable(_, let reason),
             .authenticationFailure(let reason),
             .quotaExhausted(_, let reason),
             .rateLimited(_, let reason),
             .unknownError(let reason):
            reason
        }
    }

    var nextRecoveryDate: Date? {
        switch self {
        case .temporarilyUnavailable(let retryAfter, _),
             .rateLimited(let retryAfter, _):
            retryAfter
        case .quotaExhausted(let resetsAt, _):
            resetsAt
        case .healthy, .authenticationFailure, .disabled, .unknownError:
            nil
        }
    }

    /// True when the account can accept a new request at `now`.
    func isUsable(at now: Date = .now) -> Bool {
        switch self {
        case .healthy:
            return true
        case .temporarilyUnavailable(let retryAfter, _),
             .rateLimited(let retryAfter, _):
            guard let retryAfter else { return false }
            return retryAfter <= now
        case .quotaExhausted(let resetsAt, _):
            guard let resetsAt else { return false }
            return resetsAt <= now
        case .authenticationFailure, .disabled, .unknownError:
            return false
        }
    }

    /// True when the account is blocked specifically awaiting a future reset or cooldown expiration.
    func isWaitingForReset(at now: Date = .now) -> Bool {
        switch self {
        case .quotaExhausted(let resetsAt, _):
            guard let resetsAt else { return true }
            return resetsAt > now
        case .rateLimited(let retryAfter, _),
             .temporarilyUnavailable(let retryAfter, _):
            guard let retryAfter else { return false }
            return retryAfter > now
        case .healthy, .authenticationFailure, .disabled, .unknownError:
            return false
        }
    }
}
