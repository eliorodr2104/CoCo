import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Sidebar replies")
struct SidebarReplyTests {

    @Test("Only a chat that is not on screen is marked, and nothing is saved for it")
    func marksOtherChatsAlone() {
        let sidebar = SidebarViewModel(projects: SidebarViewModel.makeSampleProjects(primaryThreadID: UUID()))
        let threads = sidebar.projects.flatMap(\.threads)
        var saves   = 0
        sidebar.onStateChanged = { saves += 1 }

        sidebar.noteReply(in: threads[0].id)
        #expect(sidebar.selectedThreadID == threads[0].id)
        #expect(sidebar.replies.isEmpty)

        sidebar.noteReply(in: threads[1].id)
        sidebar.noteReply(in: threads[1].id)
        #expect(sidebar.replies == [threads[1].id: 2])
        #expect(saves == 0)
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
