#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("A plan and the notices in the chat")
struct PlanRowTests {

    private let source = InMemoryConversationSource()
    private let chat   = UUID()

    /// The chat in a window that is never shown.
    private func open() async -> (TranscriptController, NSWindow) {
        let controller = TranscriptController(source: source, workspace: SystemWorkspaceOpening())
        let window     = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        controller.scrollView.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView?.addSubview(controller.scrollView)
        controller.open(chat)
        await controller.settle()
        return (controller, window)
    }

    private func rail(_ states: [PlanStep.State], isLive: Bool = true) -> PlanRailView.Rail {
        PlanRailView.Rail(states: states, top: 20, nodes: states.indices.map { 40 + 30 * CGFloat($0) }, isLive: isLive, theme: .graphite)
    }

    @Test("A step opens in place, says where it stands, and closes to the height it had")
    func opensSteps() async throws {
        let long  = String(repeating: "Move every test over to a clock that it controls itself. ", count: 5)
        let steps = [PlanStep("Look", .completed), PlanStep(long, .inProgress, detail: "One suite at a time."), PlanStep("Test")]
        await source.appendEvent(in: chat, type: .executionStarted)
        let event = await source.appendEvent(in: chat, type: .planUpdated, summary: PlanStep.written(steps))
        let (controller, window) = await open()
        defer { window.close() }
        func plan() throws -> PreparedRow { try #require(controller.rows.first { $0.item.id == .event(event.id) }) }

        let closed = try plan()
        #expect(closed.item.kind == .plan(steps, isLive: true))
        #expect(RowAction.actions(in: closed) == steps.indices.map { .togglePlanStep(index: $0) })
        controller.perform(.togglePlanStep(index: 1), in: .event(event.id))
        await controller.settle()
        let opened = try plan()
        #expect(opened.item.kind == .plan(steps, open: [1], isLive: true))
        #expect(opened.text.string.hasSuffix("One suite at a time.\nStep 2 of 3 · In progress\nTest"))
        // The whole title takes more than the one line it had.
        #expect(opened.geometry.blocks[2].height > 2 * closed.geometry.blocks[2].height)
        #expect(TranscriptWording.accessibilityLabel(for: opened.item, assistantName: "", content: nil).contains("in progress: One suite at a time."))

        let index = try #require(controller.rows.firstIndex { $0.item.id == .event(event.id) })
        let view  = try #require(controller.rowView(at: index))
        #expect(view.planStep(at: CGPoint(x: opened.geometry.blocks[2].midX, y: opened.geometry.blocks[2].midY)) == 1)
        #expect(view.planStep(at: CGPoint(x: opened.geometry.blocks[3].midX, y: opened.geometry.blocks[3].midY)) == nil)
        #expect(view.planRail?.rail?.nodes.count == 3)

        controller.perform(.togglePlanStep(index: 1), in: .event(event.id))
        await controller.settle()
        #expect(try plan().geometry == closed.geometry)

        // Over with its turn, a step left under way is not worked at any more.
        await source.appendEvent(in: chat, type: .executionCompleted)
        controller.refresh()
        await controller.settle()
        #expect(try plan().item.kind == .plan(steps))
    }

    @Test("The rail is one path from node to node, lit down to the step under way")
    func rails() {
        let rail  = rail([.completed, .inProgress, .pending])
        let path  = PlanRailView.path(of: rail)
        #expect(path.boundingBox.minY == 20 && path.boundingBox.maxY == 100 - PlanNodeLayer.radius)
        #expect((0 ..< 3).map { PlanRailView.isLit($0, in: rail) } == [true, true, false])
        let stops = PlanRailView.stops(of: rail)
        #expect(stops == stops.sorted() && stops.last == 1)
        // What is not lit has its colours in no length at all, under the node it starts from.
        #expect(Set(stops[14 ..< 20]) == [0.7])
        #expect(PlanRailView.isLit(1, in: self.rail([.completed, .pending])))
    }

    @Test("Only the step under way breathes: in the window in front, while the agent works, and not under Reduce Motion")
    func breathes() {
        func breathing(isLive: Bool = true, isInFront: Bool = true, reducesMotion: Bool = false) -> [Bool] {
            let view = PlanRailView()
            view.isInFront     = { _ in isInFront }
            view.reducesMotion = { reducesMotion }
            view.show(rail([.completed, .inProgress, .pending], isLive: isLive), isSame: false)
            return view.marks.map(\.isBreathing)
        }
        #expect(breathing() == [false, true, false])
        #expect(breathing(isLive: false) == [false, false, false])
        #expect(breathing(isInFront: false) == [false, false, false])
        #expect(breathing(reducesMotion: true) == [false, false, false])
    }

    @Test("A long notice is centred line by line, and a change of model is one line of two names")
    func notices() async throws {
        let reason = "HTTP 401 from https://docs.example.com/mcp?token=canary sent Authorization: Bearer canary and was refused"
        await source.appendEvent(in: chat, type: .notice, summary: AgentNotice.serverFailed("docs", reason: reason, hiding: []).text)
        await source.appendEvent(in: chat, type: .notice, summary: "Model changed from claude-opus-5-5 to gpt-6-luna")
        let (controller, window) = await open()
        defer { window.close() }

        let rows = controller.rows.filter { if case .notice = $0.item.kind { true } else { false } }
        #expect(rows.map(\.text.string).allSatisfy { !$0.contains("canary") } && rows[0].text.string.contains(SecretRedaction.mark))
        #expect(PreparedText.plain(rows[1].text.string) == "Opus 5.5\u{2003}→\u{2003}GPT-6 Luna")
        #expect(rows[1].item.copyText == "Model changed from Opus 5.5 to GPT-6 Luna")
        for row in rows { #expect(abs(row.geometry.blockTexts[0].midX - row.geometry.surface.midX) <= 1) }

        let block = rows[0].text.blocks[0]
        let stack = RowPreparation.textStack(block.attributed(TranscriptStyle()), width: rows[0].geometry.blockTexts[0].width)
        var middles: [CGFloat] = []
        stack.1.enumerateLineFragments(forGlyphRange: stack.1.glyphRange(for: stack.2)) { _, used, _, _, _ in middles.append(used.midX) }
        #expect(middles.count > 1)
        for middle in middles { #expect(abs(middle - rows[0].geometry.blockTexts[0].width / 2) <= 2) }
    }

    @Test("Words reach 4.5:1 on every theme's ground, and the signs beside them 3:1", arguments: CoCoTheme.allCases, [false, true])
    func contrast(theme: CoCoTheme, isDark: Bool) throws {
        var environment = EnvironmentValues()
        environment.colorScheme = isDark ? .dark : .light
        let ground = Color(theme.groundColorName).resolve(in: environment)
        let style  = TranscriptStyle(theme: theme)
        for role in [PreparedText.Role.toolTitle, .toolCaption, .toolThought, .toolPlace, .notice, .noticeName] {
            let run   = PreparedText.Run(range: NSRange(location: 0, length: 1), role: role)
            let color = try #require(PreparedText.attributes(run, style)[.foregroundColor] as? NSColor)
            var ink: Color.Resolved?
            try #require(NSAppearance(named: isDark ? .darkAqua : .aqua)).performAsCurrentDrawingAppearance {
                ink = color.usingColorSpace(.sRGB).map { Color(.sRGB, red: $0.redComponent, green: $0.greenComponent, blue: $0.blueComponent, opacity: $0.alphaComponent).resolve(in: environment) }
            }
            let ratio = try #require(ink).over(ground).contrast(with: ground)
            #expect(ratio >= 4.5, "\(theme.title) \(role): \(ratio)")
        }
        let ink = PlanInk(theme: theme, isDark: isDark)
        for state in PlanStep.State.allCases {
            let ratio = ink.color(of: state).resolve(in: environment).contrast(with: ground)
            #expect(ratio >= (state == .pending ? 3 : 4.5), "\(theme.title) \(state): \(ratio)")
        }
    }
}
#endif
