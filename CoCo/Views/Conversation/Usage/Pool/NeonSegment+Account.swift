import Foundation

nonisolated extension NeonSegment {

    /// The part of `account` in the bar of one limit, of which it has `left`. `limit` is the name of one that the others
    /// do not have.
    init(
        _ account: CLIProxyAccountLimits,
        label    : String,
        left     : Double?,
        resetsAt : Date?,
        limit    : String? = nil,
        at now   : Date
    ) {
        let condition = Self.condition(of: account, left: left, at: now)
        let notice    = Self.notice(for: account, condition, at: now)
        let resetsAt  = [resetsAt, account.health.nextRecoveryDate].compactMap(\.self).first { $0 > now }
        let figure    = PoolWording.left(left ?? 0, resetsAt: resetsAt, at: now)

        self.init(
            id       : account.id,
            name     : account.displayName,
            label    : label,
            condition: condition,
            left     : left ?? (condition == .spent ? 0 : nil),
            note     : notice ?? PoolWording.short(left ?? 0, resetsAt: resetsAt, at: now),
            words    : notice ?? (limit.map { "\($0): \(figure)" } ?? figure),
            help     : Self.help(for: account, condition, at: now)
        )
    }

    /// What tells `names` apart: of an address the part before the `@`, unless two have the same.
    static func labels(for names: [String]) -> [String] {
        let short = names.map { String($0.prefix { $0 != "@" }) }
        return zip(names, short).map { name, label in
            label.isEmpty || short.count(where: { $0 == label }) > 1 ? name : label
        }
    }

    private static func condition(
        of account: CLIProxyAccountLimits,
        left      : Double?,
        at now    : Date
    ) -> Condition {
        let isUsable = account.health.isUsable(at: now)
        switch account.health {
        case .authenticationFailure:
            return .refused
        case .rateLimited where !isUsable, .temporarilyUnavailable where !isUsable:
            return .paused
        case .unknownError:
            return .unknown
        case .quotaExhausted where !isUsable && isStoppedEarly(account):
            return .spent
        default:
            guard let left else { return .unknown }
            return left > 0 ? .open : .spent
        }
    }

    /// Its provider may stop an account before any of the figures comes to nothing.
    private static func isStoppedEarly(_ account: CLIProxyAccountLimits) -> Bool {
        !account.windows.contains { $0.remainingFraction == 0 }
    }

    /// Said in place of a figure that is not what matters.
    private static func notice(
        for account: CLIProxyAccountLimits,
        _ condition: Condition,
        at now     : Date
    ) -> String? {
        switch condition {
        case .open:
            return nil
        case .refused:
            return "Sign in again"
        case .paused, .spent:
            if condition == .spent, !isStoppedEarly(account) { return nil }
            guard let end = account.health.nextRecoveryDate, end > now else { return condition == .paused ? "Paused" : "Limit reached" }
            return "Back in \(CLIProxyPooledLimits.compactCountdown(until: end, from: now))"
        case .unknown:
            if case .unknownError = account.health { return "Unavailable" }
            return "No quota data"
        }
    }

    private static func help(
        for account: CLIProxyAccountLimits,
        _ condition: Condition,
        at now     : Date
    ) -> String? {
        let provider = CLIProxyPooledLimits.providerTitle(for: account.providerKey.lowercased())
        switch condition {
        case .refused: return "\(provider) refused this account. Sign in to it again in CLIProxyAPI."
        case .paused:  return "\(provider) asked it to slow down. Chats use the other accounts meanwhile."
        case .unknown:
            if case .unknownError = account.health { return "CLIProxyAPI reports a problem with this account." }
            return "\(provider) gave no quota for this account."
        case .open, .spent:
            guard account.isStaleReading else { return nil }
            return "Last read \(PoolWording.age(of: account.checkedAt, at: now))"
        }
    }
}
