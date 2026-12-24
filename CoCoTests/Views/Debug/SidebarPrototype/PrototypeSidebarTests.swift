#if DEBUG && os(macOS)
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Sidebar prototypes")
struct PrototypeSidebarTests {

    private let model = PrototypeSidebarModel()

    @Test("Values of a group are alternatives, and groups have to agree")
    func filters() {
        let now   = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let chats = PrototypeSamples.projects(now: now).flatMap(\.chats)
        func shown(_ filter: PrototypeFilter) -> Set<UUID> {
            Set(chats.filter { filter.matches($0, now: now) }.map(\.id))
        }

        let waiting = shown(PrototypeFilter(statuses: [.waiting]))
        let failed  = shown(PrototypeFilter(statuses: [.failed]))
        let either  = shown(PrototypeFilter(statuses: [.waiting, .failed]))
        #expect(!waiting.isEmpty && !failed.isEmpty)
        #expect(either == waiting.union(failed))

        let codex = shown(PrototypeFilter(providers: [.codex]))
        #expect(shown(PrototypeFilter(statuses: [.waiting, .failed], providers: [.codex])) == either.intersection(codex))
    }

    @Test("The filter says itself in words")
    func phrase() {
        #expect(PrototypeFilter().phrase == "Every chat")
        #expect(PrototypeFilter(statuses: [.failed, .waiting], period: .week).phrase == "Waiting or Failed · Last 7 days")
        #expect(PrototypeFilter(statuses: [.failed, .waiting, .unread]).phrase == "Waiting, Unread, or Failed")
    }

    @Test("A filter never hides that a chat waits for the person")
    func hiddenWaiting() {
        let waiting = Set(model.projects.flatMap(\.chats).filter { $0.thread.status == .waiting }.map(\.id))
        model.filter = PrototypeFilter(statuses: [.working])
        #expect(Set(model.hiddenWaiting) == waiting)

        model.revealWaiting()
        #expect(model.hiddenWaiting.isEmpty)
        #expect(waiting.isSubset(of: Set(model.rows.map(\.id))))
    }

    @Test("What is under the pointer in the filters moves no row")
    func preview() {
        let rows = model.rows
        model.highlight(.status(.failed))
        #expect(model.rows == rows)
        for chat in model.projects.flatMap(\.chats) {
            #expect(model.isDimmed(chat) == (chat.thread.status != .error))
        }

        // Chosen, it is the list that says it. One more of its group takes nothing away.
        model.choose(.status(.failed))
        #expect(model.preview == nil && model.highlighted == .status(.failed))
        model.highlight(.status(.waiting))
        #expect(model.rows.count < rows.count)
        #expect(model.projects.flatMap(\.chats).allSatisfy { !model.filter.matches($0, now: .now) || !model.isDimmed($0) })
    }

    @Test("Lines are chosen and taken back, and clearing them leaves the search")
    func choosing() {
        model.filter.query = "a"
        model.choose(.status(.waiting))
        model.choose(.status(.unread))
        model.choose(.provider(.codex))
        model.choose(.period(.week))
        model.choose(.period(.month))
        #expect(model.filter == PrototypeFilter(statuses: [.waiting, .unread], providers: [.codex], period: .month, query: "a"))
        #expect(PrototypeFilterValue.groups.flatMap(\.values).count { model.filter.contains($0) } == 4)

        model.choose(.status(.unread))
        #expect(!model.filter.contains(.status(.unread)))
        model.clear()
        #expect(model.filter == PrototypeFilter(query: "a"))
    }

    @Test("The arrows go along a group and from one to the next, and stop at the ends")
    func arrows() {
        func next(_ value: PrototypeFilterValue?, _ across: Int, _ down: Int) -> PrototypeFilterValue? {
            PrototypeFilterValue.next(to: value, across: across, down: down)
        }
        #expect(next(nil, 0, 1) == .status(.working))
        #expect(next(.status(.working), -1, 0) == .status(.working))
        #expect(next(.status(.working), 1, 0) == .status(.waiting))
        #expect(next(.status(.failed), 0, 1) == .provider(.mistral))
        // The bar has one less than the boxes over it.
        #expect(next(.provider(.mistral), 0, 1) == .period(.month))
        #expect(next(.period(.month), 1, 1) == .period(.month))
        #expect(next(.period(.today), 0, -1) == .provider(.claudeCode))
    }

    @Test("Boxes that are on are joined from the first to the last, wherever they are in the row")
    func boxRoot() throws {
        let row = (0 ..< 4).map { CGRect(x: 4 + CGFloat($0) * 82, y: 0, width: 74, height: 54) }
        #expect(PrototypeBoxRoot.path(joining: []) == nil)
        #expect(PrototypeBoxRoot.path(joining: [row[1]]) == nil)

        let apart = try #require(PrototypeBoxRoot.path(joining: [row[3], row[0]])).boundingBoxOfPath
        #expect(apart.minX == PrototypeBoxRoot.stem(row[0]) && apart.maxX == PrototypeBoxRoot.stem(row[3]))
        #expect(apart.maxY == 54 + PrototypeBoxRoot.drop)
        #expect(apart.maxY + PrototypeBranch.lineWidth / 2 <= PrototypeFilterBoxes.height)
    }

    @Test("A box moves when it is turned on, and never without motion")
    func boxMotion() {
        let row = (0 ..< 2).map { CGRect(x: CGFloat($0) * 82, y: 0, width: 74, height: 54) }
        func boxes(_ on: [Bool]) -> [PrototypeBoxLightView.Box] {
            zip([PrototypeFilterValue.status(.waiting), .status(.unread)], zip(row, on)).map { id, box in
                .init(id: id, frame: box.0, color: CGColor(gray: 1, alpha: 1), isChosen: box.1, isHighlighted: false)
            }
        }
        for isStill in [false, true] {
            let view = PrototypeBoxLightView(frame: CGRect(x: 0, y: 0, width: 164, height: 67))
            let look = PrototypeBoxLightView.Look(ink: CGColor(gray: 1, alpha: 1), isDark: true, isStill: isStill)
            view.show(boxes([true, false]), look: look)
            #expect(!view.isJoined && !view.isMoving)
            view.show(boxes([true, true]), look: look)
            #expect(view.isJoined)
            #expect(view.isSpringing == !isStill)
            view.show(boxes([false, true]), look: look)
            #expect(!view.isJoined)
        }
    }

    @Test("Light is for three at most, and for one in a project")
    func lightBudget() {
        model.storm()
        #expect(model.lights.count <= 3)
        #expect(Set(model.lights.map(\.projectID)).count == model.lights.count)

        model.staysStill = true
        let lights = model.lights
        model.start()
        #expect(model.lights == lights)
    }

    @Test("Rows follow each other with no space between, closed projects too")
    func layout() throws {
        model.toggle(try #require(model.projects.first).id)
        #expect(model.rows.count == 8 + 7 * 40)
        for (row, next) in zip(model.rows, model.rows.dropFirst()) {
            #expect(row.y + row.height == next.y)
        }
    }

    @Test("A trunk ends with its last chat, and is not drawn out of sight")
    func trunks() throws {
        let all = PrototypeTrunk.trunks(in: model.rows, window: 0 ... 100_000)
        #expect(all.count == 8)
        #expect(all.allSatisfy { !$0.isCut })

        let part = try #require(PrototypeTrunk.trunks(in: model.rows, window: 480 ... 960).first)
        #expect(part.top == 480 && part.bottom == 960 && part.isCut)
    }

    @Test("A branch is one line from the project to the node, and leaves the trunk along it", arguments: [0.3, 0.66, 1])
    func branch(length: CGFloat) {
        let path = PrototypeBranch(top: 10, y: 200, endX: 21, length: length).path(in: .zero)
        var starts = 0
        path.forEach { if case .move = $0 { starts += 1 } }
        #expect(starts == 1)

        let whole = PrototypeBranch.Bend(y: 200, endX: 21)
        let bend  = whole.cut(at: length)
        #expect(bend.fork == whole.fork)
        #expect(bend.control1.x == PrototypeBranch.trunkX)
        #expect(path.boundingRect.minY == 10)
        if length == 1 {
            #expect(bend == whole)
        }
    }

    @Test("Shut, the filters are in the pill; open, each piece is on its own")
    func morph() {
        let slot  = CGRect(x: 10, y: 50, width: 252, height: 32)
        let panel = CGRect(x: 288, y: 46, width: 356, height: 288)
        let morph = PrototypeFilterMorph(slot: slot, filterWidth: 32, panel: panel)

        let shut = morph.pose(at: 0)
        #expect(shut.pill.contains(shut.filter))
        #expect(shut.filter.contains(shut.glass))
        #expect(shut.content == 0)

        let open = morph.pose(at: 1)
        #expect(open.glass == panel)
        #expect(open.filter.minX - open.pill.maxX == PrototypeToolbar.gap)
        #expect(open.pill.minX - open.newChat.maxX == PrototypeToolbar.gap)
        #expect(open.content == 1)
    }

    @Test("Nothing breathes in a window that is not in front")
    func breath() {
        let view = PrototypeSapLayerView(frame: .zero)
        let one  = PrototypeSapLayerView.Breath(id: UUID(), center: .zero, isFaint: false)
        view.show(breaths: [one], isAlive: true)
        #expect(view.breathing == 1)
        view.show(breaths: [one], isAlive: false)
        #expect(view.breathing == 0 && view.litLayers == 1)
        view.show(breaths: [], isAlive: true)
        #expect(view.litLayers == 0)
    }
}
#endif
