import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Sidebar list")
struct SidebarListTests {

    private let sidebar = SidebarViewModel(projects: SidebarSamples.projects())

    private var threads: [SidebarThread] { sidebar.projects.flatMap(\.threads) }

    private func thread(_ id: UUID) -> SidebarThread? { threads.first { $0.id == id } }

    private func group(_ id: UUID) -> SidebarRow.Group? {
        guard case .group(let group) = sidebar.rows.first(where: { $0.id == id })?.content else { return nil }
        return group
    }

    private func first(_ status: SidebarThreadStatus) throws -> SidebarThread {
        try #require(threads.first { $0.status == status })
    }

    // MARK: Filters

    @Test("A filter never hides that a chat waits for the person")
    func hiddenWaiting() {
        let waiting = Set(threads.filter { $0.status == .waiting }.map(\.id))
        sidebar.filter = SidebarFilter(statuses: [.working])
        #expect(Set(sidebar.hiddenWaiting) == waiting)
        sidebar.filter = SidebarFilter(query: "nothing has this name")
        #expect(Set(sidebar.hiddenWaiting) == waiting)

        sidebar.revealWaiting()
        #expect(sidebar.hiddenWaiting.isEmpty)
        #expect(Set(sidebar.rows.compactMap(\.thread?.id)) == waiting)

        // One that begins to wait while it is left out is told as well.
        sidebar.filter = SidebarFilter(statuses: [.failed])
        let idle = threads[1].id
        sidebar.updateStatus(.waiting, for: idle)
        #expect(sidebar.hiddenWaiting.contains(idle))
    }

    @Test("What needs the person or was not read shows in a closed project too")
    func closedProjects() throws {
        let project = sidebar.projects[0]
        sidebar.toggleProject(project.id)
        let closed  = try #require(group(project.id))
        #expect(!closed.isExpanded && closed.count == SidebarSamples.chatsPerProject)
        #expect(closed.summary[.working] == 1 && closed.summary[.waiting] == 1)
        #expect(closed.summary[.unread] == 1 && closed.summary[.failed] == 1)
        #expect(!sidebar.rows.contains { $0.groupID == project.id && $0.id != project.id })
    }

    @Test("What is under the pointer in the filters moves no row")
    func preview() {
        let rows = sidebar.rows
        sidebar.highlight(.status(.failed))
        #expect(sidebar.rows == rows)
        #expect(threads.allSatisfy { sidebar.isDimmed($0) == ($0.status != .error) })

        // Chosen, it is the list that says it. One more of its group takes nothing away.
        sidebar.choose(.status(.failed))
        #expect(sidebar.preview == nil && sidebar.highlighted == .status(.failed))
        sidebar.highlight(.status(.waiting))
        #expect(sidebar.rows.count < rows.count)
        #expect(sidebar.rows.compactMap(\.thread).allSatisfy { !sidebar.isDimmed($0) })
    }

    @Test("Values are chosen and taken back, and clearing them leaves the search")
    func choosing() {
        sidebar.filter.query = "a"
        for value: SidebarFilterValue in [.status(.waiting), .status(.unread), .provider(.codex), .period(.week), .period(.month)] {
            sidebar.choose(value)
        }
        #expect(sidebar.filter == SidebarFilter(statuses: [.waiting, .unread], providers: [.codex], period: .month, query: "a"))
        #expect(sidebar.filter.count == 4)

        sidebar.choose(.status(.unread))
        #expect(!sidebar.filter.contains(.status(.unread)))
        sidebar.clearFilter()
        #expect(sidebar.filter == SidebarFilter(query: "a"))
    }

    @Test("What a value counts is what choosing it shows, with the providers there are chats of")
    func counts() {
        #expect(sidebar.filterGroups[1].rows == [[ModelProvider.claudeCode, .codex, .mistral, .gemini].map(SidebarFilterValue.provider)])
        for value in sidebar.filterGroups.flatMap(\.rows).joined() {
            let count = sidebar.count(SidebarFilter().toggling(value))
            sidebar.filter = SidebarFilter().toggling(value)
            #expect(sidebar.rows.compactMap(\.thread).count == count, "\(value)")
        }
    }

    @Test("An unread chat that is opened stays in the list of the unread until the filter changes")
    func openedUnread() throws {
        let unread = try #require(threads.first { $0.hasUnreadReply })
        sidebar.filter = SidebarFilter(statuses: [.unread])
        sidebar.selectThread(unread.id)
        #expect(thread(unread.id)?.hasUnreadReply == false)
        #expect(sidebar.rows.contains { $0.id == unread.id })
        sidebar.filter.period = .month
        #expect(!sidebar.rows.contains { $0.id == unread.id })
    }

    @Test("A project with no chats says so, and is found by its name")
    func emptyProjects() {
        let empty = SidebarProject(name: "Empty")
        sidebar.projects = [empty]
        sidebar.expandedProjectIDs = [empty.id]
        #expect(sidebar.rows.map(\.content).last == .note("No chats yet"))
        #expect(Set(sidebar.rows.map(\.id)).count == 2)
        sidebar.filter.query = "emp"
        #expect(sidebar.rows.count == 2)
        sidebar.filter.statuses = [.failed]
        #expect(sidebar.rows.isEmpty)
    }

    // MARK: Pinned and archived

    @Test("A pinned chat is over the projects, once, and goes back to its own")
    func pins() throws {
        var saves = 0
        sidebar.onStateChanged = { saves += 1 }
        #expect(group(SidebarRow.pinnedID) == nil)

        let project = sidebar.projects[1]
        let chat    = project.threads[4]
        sidebar.setPinned(true, for: chat.id)
        #expect(sidebar.rows.first?.id == SidebarRow.pinnedID)
        #expect(sidebar.rows.filter { $0.id == chat.id }.map(\.groupID) == [SidebarRow.pinnedID])
        guard case .chat(_, project: "Backend Sync", isLast: true) = sidebar.rows[1].content else {
            Issue.record("The project of a pinned chat is not said")
            return
        }
        #expect(sidebar.projects[1].threads.map(\.id) == project.threads.map(\.id))

        sidebar.setPinned(false, for: chat.id)
        #expect(group(SidebarRow.pinnedID) == nil)
        #expect(sidebar.rows.first { $0.id == chat.id }?.groupID == project.id)
        #expect(saves == 2)
    }

    @Test("The archive is last and closed, a search looks in it, and a chat that goes on leaves it")
    func archives() throws {
        let chat = threads[1]
        let now  = Date.now
        sidebar.setPinned(true, for: chat.id)
        sidebar.setArchived(true, for: chat.id, now: now)
        #expect(thread(chat.id)?.archivedAt == now && thread(chat.id)?.isPinned == false)
        #expect(sidebar.rows.last?.id == SidebarRow.archivedID)
        #expect(!sidebar.rows.contains { $0.id == chat.id })
        #expect(sidebar.selectedThreadID == threads[0].id)

        sidebar.filter.query = chat.title
        #expect(sidebar.rows.first { $0.id == chat.id }?.groupID == SidebarRow.archivedID)
        sidebar.filter.query = ""

        sidebar.updateStatus(.working, for: chat.id)
        #expect(thread(chat.id)?.isArchived == false && thread(chat.id)?.archivedAt == nil)
        #expect(group(SidebarRow.archivedID) == nil)
    }

    @Test("A chat at work, or that waits for the person, can not be put away", arguments: [SidebarThreadStatus.working, .waiting])
    func staysInSight(status: SidebarThreadStatus) throws {
        let chat = try first(status)
        sidebar.setArchived(true, for: chat.id)
        #expect(thread(chat.id) == chat)
    }

    @Test("Opening the archive changes nothing that is saved of the projects")
    func shelves() {
        let expanded = sidebar.expandedProjectIDs
        sidebar.toggleProject(SidebarRow.archivedID)
        sidebar.toggleProject(SidebarRow.pinnedID)
        #expect(sidebar.expandedProjectIDs == expanded)
        #expect(sidebar.isExpanded(SidebarRow.archivedID) && !sidebar.isExpanded(SidebarRow.pinnedID))
    }

    // MARK: Light

    @Test("Light is for three at most, and for one in a project")
    func lightBudget() {
        sidebar.takeLight(true)
        for project in sidebar.projects {
            for chat in project.threads.filter({ $0.status == .idle }).prefix(2) {
                sidebar.updateStatus(.working, for: chat.id)
            }
        }
        #expect(sidebar.lights.count == SidebarLightBudget.inSidebar)
        #expect(Set(sidebar.lights.map(\.groupID)).count == sidebar.lights.count)
    }

    @Test("Nothing is lit in a window that is not in front, and what was under way is let go")
    func unseenLight() throws {
        let idle = threads.filter { $0.status == .idle }.map(\.id)
        sidebar.updateStatus(.working, for: idle[0])
        #expect(sidebar.lights.isEmpty)

        sidebar.takeLight(true)
        sidebar.updateStatus(.working, for: idle[1])
        #expect(sidebar.lights.map(\.chatID) == [idle[1]])
        sidebar.takeLight(false)
        #expect(sidebar.lights.isEmpty)
    }

    @Test("Light goes where something happened: to a turn that begins, and from an answer and a question")
    func lightWays() throws {
        sidebar.takeLight(true)
        let working = try first(.working)
        func light() -> SidebarLight? {
            defer { sidebar.lights = [] }
            return sidebar.lights.first
        }
        sidebar.updateStatus(.waiting, for: working.id)
        let question = try #require(light())
        #expect(question.way == .toProject && question.isWarm)
        // Allowed, it goes on: it did not begin.
        sidebar.updateStatus(.working, for: working.id)
        #expect(light() == nil)

        let other = sidebar.projects[1]
        sidebar.toggleProject(other.id)
        sidebar.updateStatus(.finished, for: other.threads[2].id)
        #expect(light() == nil)
        sidebar.noteReply(in: other.threads[2].id)
        let answer = try #require(light())
        #expect(answer.way == .toProject && !answer.isWarm)
        // Its project is closed: its header alone is lit.
        #expect(answer.groupID == other.id && answer.chatID == nil)

        sidebar.updateStatus(.working, for: other.threads[3].id)
        sidebar.projects.removeAll { $0.id == other.id }
        #expect(sidebar.lights.isEmpty)
    }
}
