import Foundation

/// The turns taken in CoCo over the last seven days.
nonisolated struct UsageWeek: Sendable, Hashable {

    static let length = 7

    struct Day: Sendable, Hashable, Identifiable {

        let date : Date
        let turns: Int

        var id: Date { date }
    }

    /// Oldest first, today last.
    let days  : [Day]
    /// Nil when no turn said its tokens.
    let tokens: Int?
    /// Turns the tokens are of.
    let turnsWithTokens: Int

    var turns: Int { days.reduce(0) { $0 + $1.turns } }

    /// Nil when there is no turn to tell of.
    init?(
        days all: [UsageDay],
        now     : Date = .now,
        calendar: Calendar = .current
    ) {
        let today = calendar.startOfDay(for: now)
        let dates = (0..<Self.length).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let names = dates.map { UsageLedger.day(of: $0, in: calendar.timeZone) }
        let week  = all.filter { names.contains($0.day) }
        guard week.contains(where: { $0.turns > 0 }) else { return nil }

        let counts = Dictionary(week.map { ($0.day, $0.turns) }, uniquingKeysWith: +)
        days = zip(dates, names).map { Day(date: $0, turns: counts[$1] ?? 0) }
        turnsWithTokens = week.reduce(0) { $0 + $1.turnsWithTokens }
        tokens = turnsWithTokens == 0 ? nil : week.reduce(0) { $0 + ($1.inputTokens ?? 0) + ($1.outputTokens ?? 0) }
    }
}
