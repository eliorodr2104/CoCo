import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Pinned and archived projects")
struct SidebarProjectListTests {

    private let sidebar = SidebarViewModel(projects: SidebarSamples.projects())

    private var headers: [UUID] {
        sidebar.rows.compactMap { if case .group = $0.content { $0.id } else { nil } }
    }

    private func group(_ id: UUID) -> SidebarRow.Group? {
        guard case .group(let group) = sidebar.rows.first(where: { $0.id == id })?.content else { return nil }
        return group
    }

    /// With nothing at work in it.
    private var quiet: SidebarProject { sidebar.projects[5] }

    @Test("Pinned projects are over the others and under the pinned chats, and go back to their place")
    func pins() {
        var saves = 0
        sidebar.onStateChanged = { saves += 1 }
        let ids = sidebar.projects.map(\.id)
        sidebar.setPinned(true, forProject: ids[6])
        sidebar.setPinned(true, forProject: ids[2])
        #expect(headers == [ids[2], ids[6], ids[0], ids[1], ids[3], ids[4], ids[5], ids[7]])
        #expect(group(ids[2])?.isPinned == true && group(ids[0])?.isPinned == false)
        #expect(sidebar.projects.map(\.id) == ids)

        sidebar.setPinned(true, for: sidebar.projects[0].threads[1].id)
        #expect(headers.prefix(2) == [SidebarRow.pinnedID, ids[2]])

        // A search leaves out what it does not find, in the same order.
        sidebar.filter.query = "o"
        #expect(headers.filter(ids.contains) == [ids[2], ids[6], ids[0], ids[1], ids[3], ids[4], ids[5], ids[7]].filter(headers.contains))
        sidebar.filter.query = ""

        sidebar.setPinned(false, forProject: ids[2])
        sidebar.setPinned(false, forProject: ids[6])
        #expect(headers.dropFirst() == ids[...])
        #expect(saves == 5)
    }

    @Test("A project that is put away is in the archive with its chats, unpinned, and comes back as it was")
    func archives() throws {
        let project = quiet
        let chat    = project.threads[2]
        sidebar.selectThread(chat.id)
        sidebar.setPinned(true, for: project.threads[3].id)
        sidebar.setPinned(true, forProject: project.id)
        let before = try #require(sidebar.projects.first { $0.id == project.id }).threads

        sidebar.setArchived(true, forProject: project.id)
        #expect(!sidebar.rows.contains { $0.groupID == project.id })
        #expect(headers.last == SidebarRow.archivedID && !headers.contains(SidebarRow.pinnedID))
        let archive = try #require(group(SidebarRow.archivedID))
        #expect(archive.count == 1 && archive.projects == 1 && !archive.isExpanded)
        #expect(sidebar.selectedThreadID == chat.id && sidebar.selectedContext?.project.id == project.id)

        // Open, it holds the project, which holds all of its chats, the pinned one too.
        sidebar.toggleProject(SidebarRow.archivedID)
        #expect(headers.suffix(2) == [SidebarRow.archivedID, project.id])
        #expect(group(project.id)?.isArchived == true)
        #expect(sidebar.rows.filter { $0.groupID == project.id }.compactMap(\.thread) == before)
        // It has a tree like any other.
        #expect(SidebarTrunk.trunks(in: sidebar.rows, window: 0 ... 100_000).last?.id == project.id)

        sidebar.setPinned(true, forProject: project.id)
        #expect(sidebar.projects.first { $0.id == project.id }?.isPinned == false)

        sidebar.setArchived(false, forProject: project.id)
        let after = try #require(sidebar.projects.first { $0.id == project.id })
        #expect(!after.isArchived && after.archivedAt == nil && after.threads == before)
        #expect(sidebar.rows.first { $0.id == project.threads[3].id }?.groupID == SidebarRow.pinnedID)
        #expect(group(SidebarRow.archivedID) == nil)
    }

    @Test("A search looks in the archive, and finds a project there by its name")
    func searches() {
        sidebar.setArchived(true, forProject: quiet.id)
        sidebar.filter.query = quiet.name
        #expect(headers == [SidebarRow.archivedID, quiet.id])
        #expect(sidebar.rows.compactMap(\.thread).count == SidebarSamples.chatsPerProject)
        sidebar.filter.query = "nothing has this name"
        #expect(sidebar.rows.isEmpty)
    }

    @Test("The last one put away is the first in the archive, under the chats that were put away alone")
    func order() {
        let ids  = [sidebar.projects[5].id, sidebar.projects[7].id]
        let chat = sidebar.projects[0].threads[1].id
        sidebar.updateStatus(.idle, for: sidebar.projects[7].threads[3].id)
        sidebar.setArchived(true, forProject: ids[0], now: .now)
        sidebar.setArchived(true, forProject: ids[1], now: .now + 5)
        sidebar.setArchived(true, for: chat)
        sidebar.toggleProject(SidebarRow.archivedID)
        #expect(headers.suffix(3) == [SidebarRow.archivedID, ids[1], ids[0]])
        #expect(sidebar.rows.first { $0.id == chat }?.groupID == SidebarRow.archivedID)
        #expect(group(SidebarRow.archivedID)?.count == 3)
    }

    @Test("One with a chat at work, or that waits, stays in sight")
    func staysInSight() {
        for project in sidebar.projects.prefix(3) {
            #expect(!project.canBeArchived)
            sidebar.setArchived(true, forProject: project.id)
            #expect(sidebar.projects.first { $0.id == project.id } == project)
        }
    }

    @Test("What goes on in an archived project brings it back: a turn, a new chat, its folder added again")
    func comesBack() {
        let folder = URL(filePath: "/tmp/coco-archived", directoryHint: .isDirectory)
        let id     = sidebar.addProject(from: folder).id
        func isAway() -> Bool { sidebar.projects.first { $0.id == id }?.isArchived == true }
        func putAway() {
            sidebar.setArchived(true, forProject: id)
            #expect(isAway())
        }
        putAway()
        sidebar.addProject(from: folder)
        #expect(!isAway())

        putAway()
        let chat = sidebar.createThread(in: id, title: "New", status: .idle).id
        #expect(!isAway())

        putAway()
        sidebar.updateStatus(.finished, for: chat)
        #expect(isAway())
        sidebar.updateStatus(.working, for: chat)
        #expect(!isAway())
    }

    @Test("Light for a chat of an archived project goes to a header that is there")
    func light() {
        sidebar.takeLight(true)
        let chat = quiet.threads[0].id
        sidebar.setArchived(true, forProject: quiet.id)
        sidebar.noteReply(in: chat)
        #expect(sidebar.lights.map(\.groupID) == [SidebarRow.archivedID])
        sidebar.lights = []
        sidebar.toggleProject(SidebarRow.archivedID)
        sidebar.noteReply(in: chat)
        #expect(sidebar.lights.map(\.groupID) == [quiet.id] && sidebar.lights.map(\.chatID) == [chat])
    }

    @Test("There is room under an open project, less than there was, and none between closed ones")
    func spacing() throws {
        func gaps() -> [CGFloat] {
            sidebar.rows.filter { if case .group = $0.content { true } else { false } }.map { $0.height - SidebarRow.headerHeight }
        }
        #expect(gaps() == [0] + Array(repeating: SidebarRow.sectionGap, count: 7))
        // On the 4 pt grid, and groups stay further apart than the rows in them.
        #expect(SidebarRow.sectionGap == 8)

        // The folder, and so the start of the trunk, is in the middle of the header, whatever is over it.
        for row in sidebar.rows where headers.contains(row.id) {
            #expect(row.anchorY == row.y + row.height - 15 && row.trunkTop < row.y + row.height)
        }
        let first = try #require(SidebarTrunk.trunks(in: sidebar.rows, window: 0 ... 100_000).first)
        let next  = try #require(sidebar.rows.first { $0.id == sidebar.projects[1].id })
        #expect(first.bottom < next.y)

        for project in sidebar.projects { sidebar.toggleProject(project.id) }
        #expect(gaps() == Array(repeating: 0, count: 8))
    }
}
