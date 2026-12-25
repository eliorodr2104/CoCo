#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
struct AgentInteractionBubbleViewTests {

    private static let command = AgentInteraction.Kind.permission(
        requestID: 1, toolKind: .execute, toolTitle: "git push origin main", detail: "Pushes to the remote.",
        options: [
            ACPPermissionOption(optionID: "allow", name: "Allow", kind: .allowOnce),
            ACPPermissionOption(optionID: "reject", name: "Reject", kind: .rejectOnce),
        ]
    )

    private static func question(multiple: Bool, other: Bool) -> AgentInteraction.Kind {
        .question(
            prompt: "Which one?", detail: nil,
            options: [.init(id: "a", label: "First", detail: "The first of them"), .init(id: "b", label: "Second")],
            allowsMultipleSelection: multiple, allowsOther: other
        )
    }

    private func height(_ kind: AgentInteraction.Kind, _ resolution: AgentInteraction.Resolution?, width: CGFloat) -> CGFloat {
        let card = AgentInteractionBubbleView(interaction: AgentInteraction(kind: kind, resolution: resolution), style: TranscriptStyle()) { _ in }
        let host = NSHostingView(rootView: card.frame(width: width))
        host.frame = NSRect(x: 0, y: 0, width: width, height: 1000)
        host.layoutSubtreeIfNeeded()
        return host.fittingSize.height
    }

    @Test(arguments: [360, 700] as [CGFloat])
    func anAnswerLeavesTheCardAsHighAsItWas(width: CGFloat) {
        let asked = height(Self.command, nil, width: width)
        for answer in [.approved(optionID: "allow", label: "Allow"), .denied(optionID: "reject", label: "Reject"), .cancelled] as [AgentInteraction.Resolution] {
            #expect(height(Self.command, answer, width: width) == asked)
        }
        for multiple in [false, true] {
            for other in [false, true] {
                let kind  = Self.question(multiple: multiple, other: other)
                let asked = height(kind, nil, width: width)
                #expect(height(kind, .cancelled, width: width) == asked)
                #expect(height(kind, .answered(optionIDs: ["a"], labels: ["First"], otherText: nil), width: width) == asked)
                #expect(height(kind, .answered(optionIDs: [], labels: [], otherText: "Another"), width: width) == asked)
            }
        }
    }

    @Test("The main button allows once, wherever the agent puts what allows for good")
    func mainButtonAllowsOnce() {
        func main(_ options: [ACPPermissionOption]) -> String? {
            AgentInteraction(kind: .permission(requestID: 1, toolKind: .edit, toolTitle: "Edit", detail: nil, options: options)).primaryOption?.optionID
        }
        let always = ACPPermissionOption(optionID: "always", name: "Allow for this session", kind: .allowAlways)
        let once   = ACPPermissionOption(optionID: "once", name: "Allow", kind: .allowOnce)
        #expect(main([always, once]) == "once")
        #expect(main([always]) == nil)
    }

    @Test(arguments: [360, 700] as [CGFloat])
    func offeringToRememberDoesNotChangeTheHeight(width: CGFloat) {
        var card = AgentInteraction(kind: Self.command)
        card.canRemember = true
        let host = NSHostingView(rootView: AgentInteractionBubbleView(interaction: card, style: TranscriptStyle()) { _ in }.frame(width: width))
        host.frame = NSRect(x: 0, y: 0, width: width, height: 1000)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.height == height(Self.command, nil, width: width))
    }

    /// A question in a window of its own, which the keyboard is given to as the transcript gives it.
    private final class Asked {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        let host  : NSHostingView<InteractionCard>
        var actions: [AgentInteractionAction] = []

        init(_ kind: AgentInteraction.Kind) {
            var act: (AgentInteractionAction) -> Void = { _ in }
            host = NSHostingView(rootView: InteractionCard(bubble: AgentInteractionBubbleView(
                interaction: AgentInteraction(kind: kind), style: TranscriptStyle(), onAction: { act($0) }
            )))
            window.isReleasedWhenClosed = false
            window.contentView = host
            act = { [unowned self] in actions.append($0) }
        }

        func open() async throws {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
            host.takeKeyboard()
            try await Task.sleep(for: .milliseconds(50))
        }

        func press(_ code: UInt16, _ characters: String) async throws {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = try #require(NSEvent.keyEvent(
                    with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                    isARepeat: false, keyCode: code
                ))
                window.sendEvent(event)
            }
            try await Task.sleep(for: .milliseconds(50))
        }

        func down() async throws { try await press(125, "\u{F701}") }
        func space() async throws { try await press(49, " ") }
        func enter() async throws { try await press(36, "\r") }
        func escape() async throws { try await press(53, "\u{1B}") }

        var submitted: [[String]] {
            actions.compactMap { if case .submitQuestion(_, let ids, _) = $0 { ids } else { nil } }
        }
    }

    @Test("The keyboard alone answers a question")
    func answersWithTheKeyboard() async throws {
        let one = Asked(Self.question(multiple: false, other: true))
        try await one.open()
        try await one.down()
        try await one.enter()
        #expect(one.submitted == [["b"]])

        let first = Asked(Self.question(multiple: false, other: false))
        try await first.open()
        try await first.enter()
        #expect(first.submitted == [["a"]])

        let many = Asked(Self.question(multiple: true, other: true))
        try await many.open()
        try await many.space()
        try await many.down()
        try await many.space()
        try await many.enter()
        #expect(many.submitted == [["a", "b"]])
    }

    @Test("Escape skips a question, from an answer and from the field")
    func skipsWithTheKeyboard() async throws {
        for steps in [0, 2] {
            let asked = Asked(Self.question(multiple: false, other: true))
            try await asked.open()
            for _ in 0 ..< steps { try await asked.down() }
            try await asked.escape()
            #expect(asked.actions.count == 1)
            guard case .cancel = asked.actions.first else {
                Issue.record("Escape did not skip after \(steps) steps")
                continue
            }
        }
    }

    @Test("What is written takes the place of a single choice")
    func writtenAnswerIsTheOnlyOne() async throws {
        let asked = Asked(Self.question(multiple: false, other: true))
        try await asked.open()
        try await asked.down()
        try await asked.down()
        try await asked.press(7, "x")
        try await asked.enter()
        guard case .submitQuestion(_, let ids, let other) = asked.actions.first else {
            Issue.record("Nothing was submitted")
            return
        }
        #expect(ids.isEmpty)
        #expect(other == "x")
    }
}
#endif
