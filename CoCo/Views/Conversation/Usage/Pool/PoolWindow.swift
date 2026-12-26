import Foundation

/// One limit of a provider's accounts, such as the weekly one, divided by account.
nonisolated struct PoolWindow: Identifiable, Hashable, Sendable {

    let id      : String
    let title   : String
    /// What the accounts that tell it have left together, from 0 to 1.
    let left    : Double
    /// When the first of them has more again.
    let resetsAt: Date?
    /// One for each account, those that do not tell it included, in the same order for every limit.
    let segments: [NeonSegment]

    init(
        _ pool  : CLIProxyPooledLimits.WindowPool,
        accounts: [CLIProxyAccountLimits],
        labels  : [String],
        at now  : Date
    ) {
        id       = pool.id
        title    = pool.title
        left     = pool.remainingFraction
        resetsAt = pool.nextRecoveryAt
        segments = zip(accounts, labels).map { account, label in
            let slot = pool.slots.first { $0.accountID == account.id }
            return NeonSegment(account, label: label, left: slot?.remainingFraction, resetsAt: slot?.resetsAt, at: now)
        }
    }
}
