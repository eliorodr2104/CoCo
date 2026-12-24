import Foundation
import Testing
@testable import CoCo

struct UsageWeekTests {

    @Test("Counts the turns of the last seven days, today included, and has nothing to say without any")
    func week() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Rome"))
        let now = Date(timeIntervalSince1970: 1_798_000_000)

        func day(_ ago: Int, turns: Int, tokens: Int? = nil, _ provider: ModelProvider = .codex) throws -> UsageDay {
            let date = try #require(calendar.date(byAdding: .day, value: -ago, to: now))
            var day  = UsageDay(day: UsageLedger.day(of: date, in: calendar.timeZone), provider: provider, model: nil)
            if let tokens { day.add(TurnUsage(inputTokens: tokens, outputTokens: 1)) }
            day.turns = turns
            return day
        }

        let all  = try [day(0, turns: 2, tokens: 9), day(0, turns: 1, .claudeCode), day(6, turns: 4), day(7, turns: 50)]
        let week = try #require(UsageWeek(days: all, now: now, calendar: calendar))
        #expect(week.days.map(\.turns) == [4, 0, 0, 0, 0, 0, 3])
        #expect(week.turns == 7 && week.tokens == 10 && week.turnsWithTokens == 1)
        #expect(try UsageWeek(days: [day(7, turns: 3)], now: now, calendar: calendar) == nil)
        #expect(try UsageWeek(days: [day(1, turns: 3)], now: now, calendar: calendar)?.tokens == nil)
    }
}
