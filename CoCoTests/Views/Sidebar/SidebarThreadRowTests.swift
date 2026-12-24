import Foundation
import Testing
@testable import CoCo

@MainActor
struct SidebarThreadRowTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func timestamp(daysAgo days: Double) -> String {
        // A Wednesday at noon.
        let now = Date(timeIntervalSince1970: 1_798_027_200)
        return SidebarThreadRow.timestamp(now.addingTimeInterval(-days * 86_400), now: now, calendar: calendar)
    }

    @Test("The time of a thread gets shorter on detail the further back it is")
    func timestamps() {
        #expect(timestamp(daysAgo: 0).contains(":"))
        #expect(timestamp(daysAgo: 1) == "Yesterday")
        // The last minute of yesterday is yesterday, however recent.
        #expect(timestamp(daysAgo: 0.51) == "Yesterday")
        #expect(timestamp(daysAgo: 3).filter(\.isNumber).isEmpty)
        #expect(!timestamp(daysAgo: 60).contains("2026"))
        #expect(timestamp(daysAgo: 500).contains("2025"))
    }

    @Test("A search opens the projects it finds something in")
    func sections() {
        let viewModel = SidebarViewModel(projects: SidebarViewModel.makeSampleProjects(primaryThreadID: UUID()))
        viewModel.toggleProject(viewModel.projects[1].id)
        func open() -> [Bool] {
            viewModel.rows.compactMap { row in
                if case .group(let group) = row.content { group.isExpanded } else { nil }
            }
        }
        #expect(open() == [true, false])

        viewModel.filter.query = "token"
        #expect(open() == [true])
        #expect(viewModel.rows.compactMap(\.thread?.title) == ["Token refresh retry"])
    }
}
