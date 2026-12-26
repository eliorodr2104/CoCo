import Foundation

/// The figures of the period the dashboard covers. Unlike `UsageDigest`, there is one from the first turn on.
nonisolated struct UsageTally: Equatable, Sendable {

    let turns     : Int
    let activeDays: Int
    /// `nil` when no agent reported any.
    let tokens    : Int?

    init(_ digest: UsageDigest) {
        turns      = digest.turns
        activeDays = digest.activeDays
        tokens     = digest.tokens
    }

    /// `nil` without a turn in the period, which is the digest's: whole weeks up to today.
    init?(
        days recorded: [UsageDay],
        now          : Date = .now,
        calendar     : Calendar = .current
    ) {
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start,
              let start    = calendar.date(byAdding: .weekOfYear, value: 1 - UsageDigest.weeks, to: thisWeek) else {
            return nil
        }
        // Written as `2026-12-23`, days sort as text.
        let period = UsageLedger.day(of: start, in: calendar.timeZone) ... UsageLedger.day(of: now, in: calendar.timeZone)
        let kept   = recorded.filter { $0.turns > 0 && period.contains($0.day) }
        guard !kept.isEmpty else { return nil }

        turns      = kept.reduce(0) { $0 + $1.turns }
        activeDays = Set(kept.map(\.day)).count
        let counted = kept.flatMap { [$0.inputTokens, $0.outputTokens] }.compactMap(\.self)
        tokens     = counted.isEmpty ? nil : counted.reduce(0, +)
    }
}
