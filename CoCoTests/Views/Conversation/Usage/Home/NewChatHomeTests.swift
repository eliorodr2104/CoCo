import Foundation
import Testing
@testable import CoCo

@Suite("What a new chat greets with")
nonisolated struct NewChatHomeTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        calendar.firstWeekday = 2
        return calendar
    }

    /// Noon of Wednesday, 23 December 2026.
    private let now = Date(timeIntervalSince1970: 1_798_027_200)

    private func days(_ ago: some Sequence<Int>, turns: Int, tokens: Int? = nil) -> [UsageDay] {
        ago.map {
            let date = calendar.date(byAdding: .day, value: -$0, to: now) ?? now
            var day  = UsageDay(day: UsageLedger.day(of: date, in: calendar.timeZone), provider: .codex, model: nil)
            day.turns       = turns
            day.inputTokens = tokens
            return day
        }
    }

    private func home(own: [UsageDay] = [], imported: [UsageDay] = [], isReady: Bool = true, shows: Bool = true) -> NewChatHome {
        NewChatHome(
            own         : own,
            imported    : imported,
            digest      : isReady && shows ? UsageDigest(days: own + imported, now: now, calendar: calendar) : nil,
            showsFigures: shows,
            now         : now,
            calendar    : calendar
        )
    }

    private func title(_ home: NewChatHome) -> String {
        UsageGreeting(isReturning: home.isReturning, hasProject: true).title
    }

    @Test("Before the first turn there is a welcome and no figures")
    func empty() {
        let home = home()
        #expect(home.tally == nil && home.digest == nil)
        #expect(title(home) == "Welcome to CoCo")
    }

    @Test("Below the dashboard's threshold there are figures alone, under a welcome back")
    func numbersOnly() {
        let few = home(own: days(0 ..< 3, turns: 4, tokens: 100))
        #expect(few.digest == nil)
        #expect(few.tally?.turns == 12 && few.tally?.activeDays == 3 && few.tally?.tokens == 300)
        #expect(title(few) == "Welcome back")

        // Many turns on too few days.
        #expect(home(own: days(0 ..< 4, turns: 50)).tally?.turns == 200)
        #expect(home(own: days(0 ..< 1, turns: 1)).tally?.tokens == nil)
    }

    @Test("With enough turns there is the dashboard, with the same figures")
    func full() throws {
        let full = home(own: days(0 ..< 5, turns: 4))
        #expect(full.digest != nil && full.tally?.turns == 20 && full.tally?.activeDays == 5)
        #expect(title(full) == "Welcome back")
        #expect(full.tally == UsageTally(days: days(0 ..< 5, turns: 4), now: now, calendar: calendar))
    }

    @Test("Turns imported from other apps show, and welcome a first-time user all the same")
    func imported() {
        #expect(title(home(imported: days(0 ..< 9, turns: 9))) == "Welcome to CoCo")
        let few = home(imported: days(0 ..< 2, turns: 2))
        #expect(few.tally?.turns == 4 && title(few) == "Welcome to CoCo")
    }

    @Test("Turned off, with no agent ready or with nothing in the period, there are no figures but still a welcome back")
    func withoutFigures() {
        let homes = [
            home(own: days(0 ..< 3, turns: 4), shows: false),
            home(own: days(0 ..< 9, turns: 9), isReady: false),
            home(own: days(200 ..< 203, turns: 4)),
        ]
        #expect(homes.allSatisfy { $0.tally == nil && $0.digest == nil && title($0) == "Welcome back" })
    }

    @Test("What to do next follows from having a project")
    func details() {
        let asked = [false, true].flatMap { isReturning in
            [false, true].map { UsageGreeting(isReturning: isReturning, hasProject: $0) }
        }
        #expect(asked.map(\.detail) == [
            "Choose a project folder below to start.",
            "Describe a task, or ask anything about this project.",
            "Choose a project folder below to start.",
            "What should we build?",
        ])
        #expect(asked.allSatisfy { !($0.title + $0.detail).contains("\u{2014}") })
    }
}
