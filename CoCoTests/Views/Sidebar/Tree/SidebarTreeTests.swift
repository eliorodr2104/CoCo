import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Sidebar tree")
struct SidebarTreeTests {

    private let sidebar = SidebarViewModel(projects: SidebarSamples.projects())

    @Test("Rows follow each other with no space between, closed projects too")
    func layout() {
        sidebar.toggleProject(sidebar.projects[0].id)
        #expect(sidebar.rows.count == 8 + 7 * SidebarSamples.chatsPerProject)
        #expect(sidebar.rows.first?.y == 0)
        for (row, next) in zip(sidebar.rows, sidebar.rows.dropFirst()) {
            #expect(row.y + row.height == next.y)
        }
    }

    @Test("A trunk ends with its last chat, and is not drawn out of sight")
    func trunks() throws {
        let all = SidebarTrunk.trunks(in: sidebar.rows, window: 0 ... 100_000)
        #expect(all.count == 8)
        for trunk in all {
            let rows = sidebar.rows.filter { $0.groupID == trunk.id }
            let last = try #require(rows.last)
            #expect(!trunk.isCut && trunk.top == rows[0].trunkTop)
            #expect(trunk.bottom > last.anchorY && trunk.bottom < last.y + last.height)
        }

        let part = try #require(SidebarTrunk.trunks(in: sidebar.rows, window: 480 ... 960).first)
        #expect(part.top == 480 && part.bottom == 960 && part.isCut)
    }

    @Test("A project with nothing under it has no trunk")
    func bareProject() {
        sidebar.projects = [SidebarProject(name: "Empty")]
        sidebar.expandedProjectIDs = [sidebar.projects[0].id]
        #expect(sidebar.rows.count == 2)
        #expect(SidebarTrunk.trunks(in: sidebar.rows, window: 0 ... 1_000).isEmpty)
    }

    @Test("A branch is one line from the project to the node, and leaves the trunk along it", arguments: [0.3, 0.66, 1])
    func branch(length: CGFloat) {
        let path = SidebarBranch(top: 10, y: 200, endX: 21, length: length).path(in: .zero)
        var starts = 0
        path.forEach { if case .move = $0 { starts += 1 } }
        #expect(starts == 1)

        let whole = SidebarBranch.Bend(y: 200, endX: 21)
        let bend  = whole.cut(at: length)
        #expect(bend.fork == whole.fork)
        #expect(bend.control1.x == SidebarBranch.trunkX)
        #expect(path.boundingRect.minY == 10)
        if length == 1 {
            #expect(bend == whole)
        }
    }

    @Test("The fill of an open row starts right after the node, and its words stay under the header's")
    func capsule() {
        let node = SidebarMetrics.rowPadding + SidebarBranch.nodeX + SidebarNode.lozenge + SidebarBranch.lineWidth / 2
        #expect(SidebarThreadRow.fillX >= node)
        #expect(SidebarThreadRow.fillX - node < 2)
        #expect(SidebarThreadRow.fillX + SidebarThreadRow.inset == SidebarMetrics.rowPadding + SidebarBranch.column)
    }

    @Test("What goes on in a chat has a branch of its own, and an open one with nothing to say has a plain one")
    func reaches() {
        func reach(_ status: SidebarThreadStatus, unread: Bool = false, open: Bool = false) -> SidebarReach {
            SidebarReach(thread: SidebarThread(title: "", lastMessageAt: .now, status: status, hasUnreadReply: unread), isSelected: open)
        }
        #expect(reach(.idle) == .none && reach(.finished) == .none)
        #expect(reach(.finished, unread: true) == .unread && reach(.idle, open: true) == .selected)
        #expect(reach(.working, open: true) == .working && reach(.waiting, unread: true) == .waiting)
        #expect(reach(.error, open: true) == .failed && SidebarReach.failed.length < 1)
    }

    #if os(macOS)
    @Test("Nothing breathes in a window that is not in front, and nothing is left when nobody works")
    func breath() {
        let view = SidebarSapLayerView(frame: .zero)
        let one  = SidebarSapLayerView.Breath(id: UUID(), center: .zero, isFaint: false)
        view.show(breaths: [one], isAlive: true)
        #expect(view.breathing == 1)
        view.show(breaths: [one], isAlive: false)
        #expect(view.breathing == 0 && view.litLayers == 1)
        view.show(breaths: [], isAlive: true)
        #expect(view.litLayers == 0)
    }
    #endif
}
