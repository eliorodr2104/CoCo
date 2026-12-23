import Foundation
import Testing
@testable import CoCo

@Suite("Usage digest")
nonisolated struct UsageDigestTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        calendar.firstWeekday = 2
        return calendar
    }

    /// Noon of Wednesday, 23 December 2026.
    private let now = Date(timeIntervalSince1970: 1_798_027_200)

    private func day(
        _ ago       : Int,
        _ turns     : Int,
        _ provider  : ModelProvider = .claudeCode,
        _ model     : String? = "claude-opus-5-5",
        input tokens: Int? = nil
    ) -> UsageDay {
        let date = calendar.date(byAdding: .day, value: -ago, to: now) ?? now
        var day  = UsageDay(day: UsageLedger.day(of: date, in: calendar.timeZone), provider: provider, model: model)
        day.turns       = turns
        day.inputTokens = tokens
        return day
    }

    private func digest(_ days: [UsageDay]) -> UsageDigest? {
        UsageDigest(days: days, now: now, calendar: calendar)
    }

    @Test("It says nothing below 20 turns or 5 active days")
    func needsEnoughToSay() {
        #expect(digest([]) == nil)
        #expect(digest((0..<4).map { day($0, 50) }) == nil)
        #expect(digest((0..<5).map { day($0, 3) }) == nil)
        #expect(digest((0..<5).map { day($0, 4) })?.turns == 20)
        // What is older than the period does not help.
        #expect(digest((0..<4).map { day($0, 50) } + [day(200, 50)]) == nil)
    }

    @Test("The weeks are whole, oldest first, and end today")
    func laysOutWeeks() throws {
        let digest = try #require(digest((0..<5).map { day($0, 4) }))
        #expect(digest.days.count == 25 * 7 + 3)
        #expect(digest.days.last?.date == calendar.startOfDay(for: now))
        #expect(digest.days.last?.turns == 4)
        #expect(digest.activeDays == 5)
    }

    @Test("Agents and models show only when there is something to compare")
    func gatesDetails() throws {
        let one = try #require(digest((0..<10).map { day($0, 4) }))
        #expect(one.agents.isEmpty)
        #expect(one.models.isEmpty)

        let fewDays = try #require(digest((0..<6).map { day($0, 4, $0 < 3 ? .codex : .claudeCode, "m\($0)") }))
        #expect(fewDays.agents.isEmpty)
        #expect(fewDays.models.count == 3)

        let both = try #require(digest((0..<10).map { day($0, 4, $0 < 3 ? .codex : .claudeCode, "m\($0 % 2)") }))
        #expect(both.agents.map(\.provider) == [.claudeCode, .codex])
        #expect(both.agents.first?.days.count == 30)
        #expect(both.agents.map(\.turns) == [28, 12])
    }

    @Test("Tokens nobody reported stay unknown")
    func keepsUnknownTokens() throws {
        #expect(try #require(digest((0..<5).map { day($0, 4) })).tokens == nil)
        #expect(try #require(digest((0..<5).map { day($0, 4, input: $0 == 0 ? 90 : nil) })).tokens == 90)
    }

    @Test("The export says of each count where it comes from")
    func exportsSources() throws {
        let json   = try UsageExport(own: [day(0, 2)], imported: [day(1, 7)], at: now).json()
        let object = try #require(JSONSerialization.jsonObject(with: json) as? [String: Any])
        let rows   = try #require(object["days"] as? [[String: Any]])
        #expect(rows.map { $0["source"] as? String } == ["coco", "imported"])
        #expect(rows.map { $0["turns"] as? Int } == [2, 7])
        #expect(rows.first?["day"] as? String == "2026-12-23")
    }
}
