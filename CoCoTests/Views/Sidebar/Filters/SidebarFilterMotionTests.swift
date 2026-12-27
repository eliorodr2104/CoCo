#if os(macOS)
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Sidebar filter boxes")
struct SidebarFilterMotionTests {

    @Test("Boxes that are on are joined from the first to the last, wherever they are in the row")
    func boxRoot() throws {
        let row = (0 ..< 4).map { CGRect(x: 4 + CGFloat($0) * 82, y: 0, width: 74, height: 54) }
        #expect(SidebarBoxRoot.path(joining: []) == nil)
        #expect(SidebarBoxRoot.path(joining: [row[1]]) == nil)

        let apart = try #require(SidebarBoxRoot.path(joining: [row[3], row[0]])).boundingBoxOfPath
        #expect(apart.minX == SidebarBoxRoot.stem(row[0]) && apart.maxX == SidebarBoxRoot.stem(row[3]))
        #expect(apart.maxY == 54 + SidebarBoxRoot.drop)
        #expect(apart.maxY + SidebarBranch.lineWidth / 2 <= SidebarFilterBoxes.height)
    }

    @Test("A box moves when it is turned on, and never without motion", arguments: [false, true])
    func boxMotion(isStill: Bool) {
        let row = (0 ..< 2).map { CGRect(x: CGFloat($0) * 82, y: 0, width: 74, height: 54) }
        func boxes(_ on: [Bool]) -> [SidebarBoxLightView.Box] {
            zip([SidebarFilterValue.status(.waiting), .status(.unread)], zip(row, on)).map { id, box in
                .init(id: id, frame: box.0, color: CGColor(gray: 1, alpha: 1), isChosen: box.1, isHighlighted: false)
            }
        }
        let view = SidebarBoxLightView(frame: CGRect(x: 0, y: 0, width: 164, height: 67))
        let look = SidebarBoxLightView.Look(ink: CGColor(gray: 1, alpha: 1), isDark: true, isStill: isStill)
        view.show(boxes([true, false]), look: look)
        #expect(!view.isJoined && !view.isMoving)
        view.show(boxes([true, true]), look: look)
        #expect(view.isJoined)
        #expect(view.isSpringing == !isStill)
        view.show(boxes([false, true]), look: look)
        #expect(!view.isJoined)

        // Opened again with both on, they are joined as soon as there is room for them.
        let again = SidebarBoxLightView(frame: .zero)
        again.show(boxes([true, true]), look: look)
        again.setFrameSize(view.frame.size)
        #expect(again.isJoined && !again.isSpringing)
    }

    @Test("Shut, the filters are in the pill; open, each piece is on its own")
    func morph() {
        let slot  = CGRect(x: 10, y: 50, width: 252, height: 32)
        let panel = CGRect(x: 288, y: 46, width: 356, height: 288)
        let morph = SidebarFilterMorph(slot: slot, filterWidth: 32, panel: panel)

        let shut = morph.pose(at: 0)
        #expect(shut.pill.contains(shut.filter))
        #expect(shut.filter.contains(shut.glass))
        #expect(shut.content == 0)

        let open = morph.pose(at: 1)
        #expect(open.glass == panel)
        #expect(open.filter.minX - open.pill.maxX == SidebarToolbar.gap)
        #expect(open.pill.minX - open.newChat.maxX == SidebarToolbar.gap)
        #expect(open.content == 1)
    }

    @Test("Over the files the pill takes in the new chat's button, which has no glass left once it has")
    func files() {
        let slot  = CGRect(x: 10, y: 50, width: 252, height: 32)
        let morph = SidebarFilterMorph(slot: slot, filterWidth: 32, panel: CGRect(x: 288, y: 46, width: 356, height: 288))
        let chats = morph.pose(at: 0)
        let files = morph.pose(at: 0, files: 1)
        #expect(files.pill == slot && files.drowned == slot.height / 2)
        #expect(chats.drowned == 0 && chats.pill.minX - chats.newChat.maxX == SidebarToolbar.gap)
        #expect(files.filter == chats.filter && files.newChat == chats.newChat)

        var last = chats
        for share in stride(from: 0, through: 1.05, by: 0.01) {
            let pose = morph.pose(at: 0, files: share)
            #expect(pose.pill.minX <= last.pill.minX && pose.pill.minX >= slot.minX && pose.pill.maxX == slot.maxX)
            #expect(pose.drowned >= last.drowned)
            last = pose
        }
    }

    @Test("In the pill the button has no glass of its own, and has all of it before the pill leaves it")
    func seam() {
        let slot  = CGRect(x: 10, y: 50, width: 252, height: 32)
        let morph = SidebarFilterMorph(slot: slot, filterWidth: 32, panel: CGRect(x: 288, y: 46, width: 356, height: 288))
        #expect(morph.pose(at: 0).sunk == slot.height / 2)
        // One line at the top and at the bottom for as long as they are one.
        #expect(morph.pose(at: 0).filter.minY == slot.minY && morph.pose(at: 0).filter.maxY == slot.maxY)

        for progress in stride(from: 0, through: 1.1, by: 0.01) {
            let pose = morph.pose(at: progress)
            #expect(pose.sunk >= 0)
            if pose.pill.maxX < slot.maxX - 1 { #expect(pose.sunk == 0) }
        }
    }

    @Test("The panel has the room its rows of boxes take")
    func panelHeight() {
        func height(_ providers: Int) -> CGFloat {
            SidebarFilterPanel.height(of: SidebarFilterValue.groups(providers: Array(ModelProvider.allCases.prefix(providers))))
        }
        #expect(height(0) < height(1) && height(1) == height(4))
        #expect(height(5) - height(4) >= SidebarFilterBoxes.height)
    }
}
#endif
