import Foundation

/// What the new chat shows of the last 26 weeks. There is one only when there is enough to say:
/// a few turns on a couple of days would be noise, not a picture.
nonisolated struct UsageDigest: Sendable, Equatable {

    static let weeks         = 26
    static let trendDays     = 30
    static let minimumTurns  = 20
    static let minimumDays   = 5

    struct Day: Sendable, Equatable, Identifiable {

        let date : Date
        let turns: Int

        var id: Date { date }
    }

    struct Agent: Sendable, Equatable, Identifiable {

        let provider: ModelProvider
        let turns   : Int
        /// The last 30 days, today last.
        let days    : [Day]

        var id: ModelProvider { provider }
    }

    struct Model: Sendable, Equatable, Identifiable {

        let name    : String
        let provider: ModelProvider
        let turns   : Int

        var id: String { "\(provider.rawValue)/\(name)" }
    }

    let turns     : Int
    let activeDays: Int
    /// Tokens read and written, cached ones aside. `nil` when no agent reported any.
    let tokens    : Int?
    /// Whole weeks up to today, oldest first.
    let days      : [Day]
    /// Busiest first; empty with fewer than two agents or seven active days, when there is nothing to compare.
    let agents    : [Agent]
    /// The three most used; empty with fewer than two models or ten turns.
    let models    : [Model]

    init?(
        days recorded: [UsageDay],
        now          : Date = .now,
        calendar     : Calendar = .current
    ) {
        let today = calendar.startOfDay(for: now)
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: today)?.start,
              let start    = calendar.date(byAdding: .weekOfYear, value: 1 - Self.weeks, to: thisWeek) else {
            return nil
        }

        var dates: [(date: Date, key: String)] = []
        var date = start
        while date <= today, let next = calendar.date(byAdding: .day, value: 1, to: date) {
            dates.append((date, UsageLedger.day(of: date, in: calendar.timeZone)))
            date = next
        }
        let shown = Set(dates.map(\.key))
        let kept  = recorded.filter { shown.contains($0.day) && $0.turns > 0 }

        func series(_ entries: [UsageDay], last count: Int) -> [Day] {
            let turns = Dictionary(entries.map { ($0.day, $0.turns) }, uniquingKeysWith: +)
            return dates.suffix(count).map { Day(date: $0.date, turns: turns[$0.key] ?? 0) }
        }

        let all    = series(kept, last: dates.count)
        let total  = kept.reduce(0) { $0 + $1.turns }
        let active = all.count { $0.turns > 0 }
        guard total >= Self.minimumTurns, active >= Self.minimumDays else { return nil }

        turns      = total
        activeDays = active
        self.days  = all

        let counted = kept.compactMap { entry -> Int? in
            guard entry.inputTokens != nil || entry.outputTokens != nil else { return nil }

            return (entry.inputTokens ?? 0) + (entry.outputTokens ?? 0)
        }
        tokens = counted.isEmpty ? nil : counted.reduce(0, +)

        let recent = Set(dates.suffix(Self.trendDays).map(\.key))
        let agents = Dictionary(grouping: kept.filter { recent.contains($0.day) }, by: \.provider)
            .compactMap { provider, entries -> Agent? in
                ModelProvider(rawValue: provider).map {
                    Agent(
                        provider: $0,
                        turns   : entries.reduce(0) { $0 + $1.turns },
                        days    : series(entries, last: Self.trendDays)
                    )
                }
            }
            .sorted { ($0.turns, $1.provider.rawValue) > ($1.turns, $0.provider.rawValue) }
        self.agents = agents.count >= 2 && active >= 7 ? Array(agents.prefix(3)) : []

        let models = Dictionary(grouping: kept.filter { $0.model != nil }) { [$0.provider, $0.model ?? ""] }
            .compactMap { key, entries -> Model? in
                ModelProvider(rawValue: key[0]).map {
                    Model(name: key[1], provider: $0, turns: entries.reduce(0) { $0 + $1.turns })
                }
            }
            .sorted { ($0.turns, $1.id) > ($1.turns, $0.id) }
        self.models = models.count >= 2 && models.reduce(0) { $0 + $1.turns } >= 10
            ? Array(models.prefix(3))
            : []
    }
}
