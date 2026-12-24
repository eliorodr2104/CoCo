import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Sidebar replies")
struct SidebarReplyTests {

    @Test("Only a chat that is not on screen is marked, and it stays unread until it is opened")
    func marksOtherChatsAlone() {
        let sidebar = SidebarViewModel(projects: SidebarViewModel.makeSampleProjects(primaryThreadID: UUID()))
        let threads = sidebar.projects.flatMap(\.threads)
        var saves   = 0
        sidebar.onStateChanged = { saves += 1 }

        sidebar.noteReply(in: threads[0].id)
        #expect(sidebar.selectedThreadID == threads[0].id)
        #expect(sidebar.replies.isEmpty)
        #expect(!sidebar.projects[0].threads[0].hasUnreadReply)
        #expect(saves == 0)

        sidebar.noteReply(in: threads[1].id)
        sidebar.noteReply(in: threads[1].id)
        #expect(sidebar.replies == [threads[1].id: 2])
        #expect(sidebar.projects[0].threads[1].hasUnreadReply)
        #expect(sidebar.projects[0].threads[1].stateTitle == "New reply")
        #expect(saves == 2)

        // Another chat opened is not this one read.
        sidebar.selectThread(threads[2].id)
        #expect(sidebar.projects[0].threads[1].hasUnreadReply)
        sidebar.selectThread(threads[1].id)
        #expect(!sidebar.projects[0].threads[1].hasUnreadReply)
        #expect(sidebar.projects[0].threads[1].status == .finished)
        #expect(sidebar.projects[0].threads[1].stateTitle == "Idle")
        sidebar.beginNewThread()
        #expect(!sidebar.projects[0].threads[1].hasUnreadReply)
    }

    @Test("A message moves the date of its chat, and one that comes late does not move it back")
    func recordsMessages() {
        let sidebar = SidebarViewModel(projects: SidebarViewModel.makeSampleProjects(primaryThreadID: UUID()))
        let thread  = sidebar.projects[1].threads[0]
        let now     = Date()

        sidebar.recordMessage(in: thread.id, at: now)
        #expect(sidebar.projects[1].threads[0].lastMessageAt == now)
        sidebar.recordMessage(in: thread.id, at: now.addingTimeInterval(-10))
        #expect(sidebar.projects[1].threads[0].lastMessageAt == now)
    }

    @Test("The chat restored on screen is read, and the others stay as they were left")
    func restoresUnread() {
        let project = UUID()
        let open    = UUID()
        let other   = UUID()
        var snapshot = PersistedConversationSnapshot(
            projects        : [.init(id: project, name: "P")],
            threads         : [
                .init(id: open, projectID: project, title: "Open", status: .finished, updatedAt: .now, hasUnreadReply: true),
                .init(id: other, projectID: project, title: "Asks", status: .waiting, updatedAt: .now, hasUnreadReply: true),
            ],
            selectedThreadID: open
        )
        snapshot.markInterruptedWork()

        let sidebar = SidebarViewModel()
        sidebar.restore(from: snapshot)
        let threads = Dictionary(uniqueKeysWithValues: sidebar.projects[0].threads.map { ($0.id, $0) })
        #expect(threads[open]?.hasUnreadReply == false)
        #expect(threads[other]?.hasUnreadReply == true)
        #expect(threads[other]?.status == .error)

        // Read, it still says that its question was cut short.
        sidebar.selectThread(other)
        #expect(sidebar.selectedContext?.thread.hasUnreadReply == false)
        #expect(sidebar.selectedContext?.thread.status == .error)
    }

    @Test("Removing the selected chat leaves its project ready for a new one, and another keeps the selection")
    func removesThreads() {
        let sidebar = SidebarViewModel(projects: SidebarViewModel.makeSampleProjects(primaryThreadID: UUID()))
        let project = sidebar.projects[0]
        var saves   = 0
        sidebar.onStateChanged = { saves += 1 }

        sidebar.removeThread(project.threads[1].id)
        #expect(sidebar.selectedThreadID == project.threads[0].id)

        sidebar.draftProjectID = nil
        sidebar.removeThread(project.threads[0].id)
        #expect(sidebar.selectedThreadID == nil)
        #expect(sidebar.draftProjectID == project.id)
        #expect(sidebar.projects[0].threads == Array(project.threads.dropFirst(2)))
        #expect(saves == 2)

        sidebar.removeThread(UUID())
        #expect(saves == 2)
    }
}
