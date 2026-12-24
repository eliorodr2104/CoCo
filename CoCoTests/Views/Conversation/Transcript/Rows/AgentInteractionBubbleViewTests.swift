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
}
#endif
