#if os(macOS)
import AppKit
import SwiftUI

/// The chat's own card for an agent's question. It can be answered, and folding the answer asks it again.
struct QuestionPreview: View {

    private static let question = AgentInteraction.Kind.question(
        prompt                 : "Where should the cache live?",
        detail                 : nil,
        options                : [
            AgentInteraction.ChoiceOption(id: "memory", label: "In memory"),
            AgentInteraction.ChoiceOption(id: "disk", label: "On disk, per project"),
            AgentInteraction.ChoiceOption(id: "both", label: "Both, memory first"),
        ],
        allowsMultipleSelection: false,
        allowsOther            : false
    )

    @State
    private var interaction = AgentInteraction(kind: question)

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        AgentInteractionBubbleView(interaction: interaction, style: TranscriptStyle(theme: theme), onAction: take, showsGround: false)
            .id(interaction.id)
            .frame(maxHeight: .infinity)
    }

    private func take(_ action: AgentInteractionAction) {
        // The answers had the keyboard, and are done with it: up and down go from feature to feature again.
        NSApp.keyWindow?.makeFirstResponder(nil)
        switch action {
        case .submitQuestion(_, let ids, let text):
            guard case .question(_, _, let options, _, _) = interaction.kind else { return }

            interaction.resolution = .answered(
                optionIDs: ids,
                labels   : options.filter { ids.contains($0.id) }.map(\.label),
                otherText: text
            )
        case .cancel:
            interaction.resolution = .cancelled
        case .toggleCollapse:
            interaction = AgentInteraction(kind: Self.question)
        case .choosePermission, .rememberPermission:
            break
        }
    }
}
#endif
