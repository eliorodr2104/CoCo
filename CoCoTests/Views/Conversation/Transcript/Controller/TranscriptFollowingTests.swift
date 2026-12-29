#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("A reader at the end stays there, and what is new is no longer new once it is in sight")
struct TranscriptFollowingTests {

    private let source = InMemoryConversationSource()
    private let chat   = UUID()
    private let agent  = UUID()

    private var card = AgentInteraction(kind: .question(
        prompt: "Which tests should I add?", detail: nil,
        options: (1 ... 4).map { .init(id: "\($0)", label: "Test \($0)", detail: "What it is for") },
        allowsMultipleSelection: true, allowsOther: true
    ))

    /// A turn that waits for an answer at the end of a chat longer than the viewport, in a window that is never shown.
    private func open() async throws -> (TranscriptController, NSWindow) {
        let before = card.createdAt.addingTimeInterval(-60)
        for number in 1 ... 20 {
            await source.appendMessage(in: chat, authorID: agent, text: "Message \(number), which is long enough to have a line.", createdAt: before)
        }
        await source.appendMessage(in: chat, authorID: nil, text: "Expire old tokens", createdAt: before)
        await source.appendEvent(in: chat, authorID: agent, type: .executionStarted, timestamp: before)
        await source.appendInteraction(card, in: chat, authorID: agent)

        let controller = TranscriptController(source: source, workspace: SystemWorkspaceOpening())
        let window     = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        controller.reducesMotion    = { true }
        controller.scrollView.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView?.addSubview(controller.scrollView)
        controller.bottomInset = 120
        controller.open(chat)
        await controller.settle()
        try #require(controller.isAtBottom && distance(controller) < 1)
        return (controller, window)
    }

    /// How far below the viewport the end is.
    private func distance(_ controller: TranscriptController) -> CGFloat {
        controller.contentHeight - controller.scrollView.contentView.bounds.maxY
    }

    private func answered(_ resolution: AgentInteraction.Resolution, folded: Bool = false) -> AgentInteraction {
        var answer = card
        answer.resolution  = resolution
        answer.isCollapsed = folded
        return answer
    }

    private func update(_ card: AgentInteraction, in controller: TranscriptController) async {
        await source.updateInteraction(card, in: chat)
        controller.interactionUpdated(card)
        await controller.settle()
    }

    private func finish(_ controller: TranscriptController) async {
        await source.appendMessage(in: chat, authorID: agent, text: "Understood. The tests you picked come first.")
        controller.refresh()
        await controller.settle()
        await source.appendEvent(in: chat, authorID: agent, type: .executionCompleted)
        controller.refresh()
        await controller.settle()
    }

    @Test("Answering, or skipping, the last question leaves a reader at the end there, to the end of the turn", arguments: [
        (.answered(optionIDs: ["1"], labels: ["Test 1"], otherText: "Two accounts at once"), false), (.cancelled, true),
    ] as [(AgentInteraction.Resolution, Bool)])
    func followsAnAnswer(resolution: AgentInteraction.Resolution, folds: Bool) async throws {
        let (controller, window) = try await open()
        defer { window.close() }

        await update(answered(resolution, folded: folds), in: controller)
        // The agent goes on, and a line at the end says so.
        try #require(controller.rows.last?.item.kind == .thinking)
        #expect(distance(controller) < 1)

        await finish(controller)
        #expect(controller.runningTurn == nil)
        #expect(distance(controller) < 1)
        #expect(controller.newActivity == nil)
    }

    @Test("A card that grows as an answer is written in it keeps a reader at the end there")
    func followsAGrowingCard() async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        let height = try #require(controller.rows.last?.geometry.interactionCard?.height)

        controller.updateInteractionHeight(height + 30, for: card.id)
        await controller.settle()
        #expect(controller.rows.last?.geometry.interactionCard?.height == height + 30)
        #expect(distance(controller) < 1)
    }

    @Test("A reader a little further up stays where they are as a question is answered")
    func leavesTheReaderAlone() async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        controller.setVisibleTop(controller.visibleTop - 20)
        let top = controller.visibleTop

        await update(answered(.answered(optionIDs: ["1"], labels: ["Test 1"], otherText: nil)), in: controller)
        await finish(controller)
        #expect(controller.visibleTop == top)
        #expect(controller.newActivity != nil)
    }

    @Test("Return folds an answered card, as a click does")
    func returnFolds() async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        var actions: [AgentInteractionAction] = []
        controller.onInteractionAction = { actions.append($0) }
        await update(answered(.answered(optionIDs: ["1"], labels: ["Test 1"], otherText: nil)), in: controller)

        controller.focus(.interaction(card.id))
        controller.activateFocused()
        #expect(actions == [.toggleCollapse(interactionID: card.id)])
    }

    @Test("Folding a card that brings the end back in sight takes the news of it away")
    func foldingClearsTheNews() async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        var card = answered(.answered(optionIDs: ["1"], labels: ["Test 1"], otherText: nil))
        await update(card, in: controller)
        controller.setVisibleTop(controller.visibleTop - 100)
        await finish(controller)
        try #require(controller.newActivity != nil && distance(controller) > TranscriptController.backAtEndDistance)

        card.isCollapsed = true
        await update(card, in: controller)
        try #require(distance(controller) < TranscriptController.backAtEndDistance)
        #expect(controller.newActivity == nil && controller.newMessageCount == 0)
        #expect(controller.scrollPill == nil)
    }

    @Test("So does a composer that gets lower, with no scroll at all")
    func aLowerComposerClearsTheNews() async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        controller.setVisibleTop(controller.visibleTop - 60)
        controller.newActivity = .statusChanges
        let top = controller.visibleTop

        controller.bottomInset -= 40
        #expect(controller.visibleTop == top)
        #expect(controller.newActivity == nil)
    }
}
#endif
