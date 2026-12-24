import Foundation
import Testing
@testable import CoCo

@Suite("Sidebar filter")
struct SidebarFilterTests {

    @Test("Values of a group are alternatives, and groups have to agree")
    func groups() {
        let now     = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let threads = SidebarSamples.projects(now: now).flatMap(\.threads)
        func shown(_ filter: SidebarFilter) -> Set<UUID> {
            Set(threads.filter { filter.matches($0, in: "P", now: now) }.map(\.id))
        }

        let waiting = shown(SidebarFilter(statuses: [.waiting]))
        let failed  = shown(SidebarFilter(statuses: [.failed]))
        let either  = shown(SidebarFilter(statuses: [.waiting, .failed]))
        #expect(!waiting.isEmpty && !failed.isEmpty)
        #expect(either == waiting.union(failed))

        let codex = shown(SidebarFilter(providers: [.codex]))
        #expect(shown(SidebarFilter(statuses: [.waiting, .failed], providers: [.codex])) == either.intersection(codex))
    }

    @Test("A search finds titles and the names of projects, whatever is around it, and a chat nobody answered in is of no provider")
    func search() {
        let thread = SidebarThread(title: "Token refresh", lastMessageAt: .now)
        func finds(_ filter: SidebarFilter) -> Bool { filter.matches(thread, in: "Backend", now: .now) }
        #expect(finds(SidebarFilter(query: "  TOKEN ")))
        #expect(finds(SidebarFilter(query: "back")))
        #expect(!finds(SidebarFilter(query: "docs")))
        #expect(!SidebarFilter(query: "  ").isActive)
        #expect(!finds(SidebarFilter(providers: Set(ModelProvider.allCases))))
    }

    @Test("Periods are whole days, as the dates in the rows are")
    func periods() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        // Half an hour into a day.
        let now = Date(timeIntervalSince1970: 1_798_027_200 - 12 * 3_600 + 1_800)
        func has(_ period: SidebarFilter.Period, hoursAgo: Double) -> Bool {
            period.contains(now.addingTimeInterval(-hoursAgo * 3_600), now: now, calendar: calendar)
        }
        #expect(has(.today, hoursAgo: 0.4) && !has(.today, hoursAgo: 1))
        #expect(has(.week, hoursAgo: 6 * 24) && !has(.week, hoursAgo: 6 * 24 + 1))
        #expect(has(.month, hoursAgo: 29 * 24) && !has(.month, hoursAgo: 30 * 24))
    }

    @Test("The filter says itself in words")
    func phrase() {
        #expect(SidebarFilter().phrase == "Every chat")
        #expect(SidebarFilter(statuses: [.failed, .waiting], period: .week).phrase == "Waiting or Failed · Last 7 days")
        #expect(SidebarFilter(statuses: [.failed, .waiting, .unread], providers: [.codex]).phrase == "Waiting, Unread, or Failed · Codex")
    }

    @Test("Providers are in rows of four, and nothing is said of them when there are none")
    func rows() {
        #expect(SidebarFilterValue.groups(providers: []).map(\.title) == ["Status", "Last active"])
        let groups = SidebarFilterValue.groups(providers: Array(ModelProvider.allCases.prefix(6)))
        #expect(groups[1].rows.map(\.count) == [4, 2])
        #expect(groups[1].rows.joined().map(\.title) == ModelProvider.allCases.prefix(6).map(\.title))
    }

    @Test("The arrows go along a row and from one to the next, and stop at the ends")
    func arrows() {
        let groups = SidebarFilterValue.groups(providers: SidebarSamples.providers + [.kimi])
        func next(_ value: SidebarFilterValue?, _ across: Int, _ down: Int) -> SidebarFilterValue? {
            SidebarFilterValue.next(to: value, in: groups, across: across, down: down)
        }
        #expect(next(nil, 0, 1) == .status(.working))
        #expect(next(.status(.working), -1, 0) == .status(.working))
        #expect(next(.status(.working), 1, 0) == .status(.waiting))
        #expect(next(.status(.failed), 0, 1) == .provider(.mistral))
        #expect(next(.provider(.mistral), 1, 0) == .provider(.mistral))
        #expect(next(.provider(.mistral), 0, 1) == .provider(.kimi))
        #expect(next(.provider(.kimi), 0, 1) == .period(.today))
        #expect(next(.period(.month), 1, 1) == .period(.month))
    }
}
