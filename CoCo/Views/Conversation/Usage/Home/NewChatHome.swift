import Foundation

/// What an empty chat has to show: nothing but words before the first turn, the bare figures while there are few, and
/// the dashboard once there is a digest.
nonisolated struct NewChatHome: Equatable, Sendable {

    /// Whether a turn was ever taken in CoCo. Those imported from other apps make nobody a returning user.
    let isReturning: Bool
    let tally      : UsageTally?
    let digest     : UsageDigest?

    /// What is known without reading the history.
    init(digest: UsageDigest?) {
        self.isReturning = digest != nil
        self.tally       = digest.map { UsageTally($0) }
        self.digest      = digest
    }

    init(
        own         : [UsageDay],
        imported    : [UsageDay],
        digest      : UsageDigest?,
        showsFigures: Bool,
        now         : Date = .now,
        calendar    : Calendar = .current
    ) {
        isReturning = own.contains { $0.turns > 0 }
        guard showsFigures else {
            tally       = nil
            self.digest = nil
            return
        }
        self.digest = digest
        if let digest {
            tally = UsageTally(digest)
        } else {
            // With enough turns for a digest and none given, no agent is ready: the history waits for one.
            tally = UsageTally(days: own + imported, now: now, calendar: calendar).flatMap {
                $0.turns < UsageDigest.minimumTurns || $0.activeDays < UsageDigest.minimumDays ? $0 : nil
            }
        }
    }
}
