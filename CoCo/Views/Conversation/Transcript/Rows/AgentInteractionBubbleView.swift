#if os(macOS)
import SwiftUI

/// Actions emitted by an `AgentInteractionBubbleView` inside the transcript.
nonisolated enum AgentInteractionAction: Sendable, Equatable {
    case choosePermission(interactionID: UUID, optionID: String?)
    case submitQuestion(interactionID: UUID, optionIDs: [String], otherText: String?)
    case cancel(interactionID: UUID)
    case toggleCollapse(interactionID: UUID)
}

/// Tailless agent-side bubble for permission requests and multiple-choice questions.
///
/// While pending, users answer or approve directly inside the transcript. Once resolved it folds into a
/// tool-style row, which opens it again in a compiled read-only state.
struct AgentInteractionBubbleView: View {

    let interaction   : AgentInteraction
    let style         : TranscriptStyle
    let onAction      : (AgentInteractionAction) -> Void
    var onHeightChange: ((CGFloat) -> Void)?

    private static let padding: CGFloat = 14
    /// Boxes and choices nest in the card's corners, as a tool card's boxes do.
    private static let innerRadius = CoCoRadii.concentric(
        outer  : CoCoRadii.card,
        padding: padding,
        min    : 8
    )

    private static let fieldHeight: CGFloat = 32

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.appearsActive)
    private var appearsActive

    @State
    private var selectedOptionIDs: Set<String> = []

    @State
    private var otherText: String = ""

    @State
    private var lastReportedHeight: CGFloat = 0

    @FocusState
    private var isOtherFocused: Bool

    /// `Color.accentColor` ignores the theme, so the accent is read from it.
    private var accent: Color {
        Color(style.theme.accentColorName)
    }

    private var prominentLabel: Color {
        style.theme.accentLabelColor(in: colorScheme, isActive: appearsActive)
    }

    /// Under what is asked, and a little stronger than the system's secondary tone.
    private var quiet: Color {
        .primary.opacity(0.68)
    }

    private var trimmedOther: String {
        otherText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var headerIconColor: Color {
        if let resolution = interaction.resolution {
            return switch resolution {
            case .approved, .answered: .green
            case .denied:              .red
            case .cancelled:           .secondary
            }
        }
        return interaction.isPermission ? .orange : accent
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 10
        ) {
            header

            promptBody

            switch interaction.kind {
            case .permission(_, _, _, _, let options):
                permissionSection(options: options)
            case .question(_, _, let options, let allowsMultiple, let allowsOther):
                questionSection(
                    options       : options,
                    allowsMultiple: allowsMultiple,
                    allowsOther   : allowsOther
                )
            }
        }
        .padding(Self.padding)
        .frame(
            maxWidth : .infinity,
            alignment: .leading
        )
        .background {
            // Only as it comes in, not when it is scrolled back to.
            if interaction.isPending, Date.now.timeIntervalSince(interaction.createdAt) < 2 {
                RequestLight(color: headerIconColor)
            }
        }
        .background(Color(style.theme.surfaceColorName), in: CoCoRadii.shape(CoCoRadii.card))
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            let rounded = newHeight.rounded(.up)
            guard rounded > 0, abs(rounded - lastReportedHeight) > 0.5 else { return }

            lastReportedHeight = rounded
            onHeightChange?(rounded)
        }
        .onChange(of: interaction.id) {
            selectedOptionIDs  = []
            otherText          = ""
            lastReportedHeight = 0
        }
    }

    private var header: some View {
        HStack(spacing: ToolLineMetrics.iconGap) {
            Image(systemName: interaction.headerSymbolName)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(headerIconColor)
                .frame(width: ToolLineMetrics.icon, height: ToolLineMetrics.icon)

            Text(interaction.headingText)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(quiet)

            if case .question(_, _, _, true, _) = interaction.kind, interaction.isPending {
                Text("Select one or more")
                    .font(.system(size: 11))
                    .foregroundStyle(quiet)
            }

            Spacer(minLength: 0)
        }
    }

    private var promptBody: some View {
        VStack(
            alignment: .leading,
            spacing  : 6
        ) {
            if interaction.isCommandPermission {
                Text(interaction.promptText)
                    .font(
                        Font(style.codeFont(ofSize: 12) as CTFont)
                    )
                    .foregroundStyle(interaction.isResolved ? .secondary : .primary)
                    .textSelection(.enabled)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(
                        maxWidth : .infinity,
                        alignment: .leading
                    )
                    .background(
                        Color(style.theme.groundColorName),
                        in: CoCoRadii.shape(Self.innerRadius)
                    )
            } else {
                Text(interaction.promptText)
                    .font(
                        .system(
                            size  : 14,
                            weight: .semibold
                        )
                    )
                    .foregroundStyle(interaction.isResolved ? .secondary : .primary)
                    .fixedSize(
                        horizontal: false,
                        vertical  : true
                    )
            }

            if let detail = interaction.detailText, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(quiet)
                    .fixedSize(
                        horizontal: false,
                        vertical  : true
                    )
            }
        }
    }

    @ViewBuilder
    private func permissionSection(options: [ACPPermissionOption]) -> some View {
        if let outcome = interaction.outcomeSummary {
            compiledOutcomePill(outcome)
        } else {
            HStack(spacing: 8) {
                Spacer(minLength: 0)

                Button("Cancel") {
                    onAction(
                        .choosePermission(
                            interactionID: interaction.id,
                            optionID     : nil
                        )
                    )
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .buttonBorderShape(.capsule)
                .controlSize(.small)

                // What refuses first and what allows last, with the least of it filled, where a dialog has its
                // main button.
                let main = options.first(where: \.allows)
                ForEach(options.filter { !$0.allows } + options.filter { $0.allows && $0 != main } + [main].compactMap(\.self)) { option in
                    if option == main {
                        Button {
                            onAction(
                                .choosePermission(
                                    interactionID: interaction.id,
                                    optionID     : option.optionID
                                )
                            )
                        } label: {
                            Text(option.name)
                                .foregroundStyle(prominentLabel)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                    } else {
                        Button(option.name) {
                            onAction(
                                .choosePermission(
                                    interactionID: interaction.id,
                                    optionID     : option.optionID
                                )
                            )
                        }
                        .buttonStyle(.bordered)
                        .tint(.primary)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func questionSection(
        options       : [AgentInteraction.ChoiceOption],
        allowsMultiple: Bool,
        allowsOther   : Bool
    ) -> some View {
        let resolvedSelection: Set<String> = {
            if case .answered(let ids, _, _) = interaction.resolution {
                return Set(ids)
            }
            return []
        }()
        let resolvedOther: String? = {
            if case .answered(_, _, let text) = interaction.resolution,
               let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines),
               !trimmed.isEmpty {
                return trimmed
            }
            return nil
        }()

        VStack(
            alignment: .leading,
            spacing  : 6
        ) {
            ForEach(options) { option in
                let isSelected = interaction.isResolved
                    ? resolvedSelection.contains(option.id)
                    : selectedOptionIDs.contains(option.id)

                InteractionOptionRow(
                    option        : option,
                    isSelected    : isSelected,
                    allowsMultiple: allowsMultiple,
                    isReadOnly    : interaction.isResolved,
                    radius        : Self.innerRadius,
                    accent        : accent
                ) {
                    toggleOption(
                        option.id,
                        allowsMultiple: allowsMultiple
                    )
                }
            }

            if allowsOther {
                if interaction.isResolved {
                    if let resolvedOther {
                        compiledOutcomePill("Other: \(resolvedOther)")
                    }
                } else {
                    otherAnswerField(allowsMultiple: allowsMultiple)
                }
            }
        }

        if interaction.isPending {
            let canSubmit = !selectedOptionIDs.isEmpty || !trimmedOther.isEmpty
            HStack(spacing: 8) {
                Spacer(minLength: 0)

                Button("Skip") {
                    onAction(.cancel(interactionID: interaction.id))
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .buttonBorderShape(.capsule)
                .controlSize(.small)

                Button {
                    submitQuestionIfValid(allowsMultiple: allowsMultiple)
                } label: {
                    Text("Submit")
                        .foregroundStyle(prominentLabel)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .disabled(!canSubmit)
            }
            .padding(.top, 2)
        } else if case .cancelled = interaction.resolution {
            compiledOutcomePill("Skipped")
        }
    }

    private func otherAnswerField(allowsMultiple: Bool) -> some View {
        // A capsule while it is one line high, which opens downwards as more is written.
        let shape = CoCoRadii.shape(Self.fieldHeight / 2)

        return TextField(
            "Other answer…",
            text: $otherText,
            axis: .vertical
        )
        .textFieldStyle(.plain)
        .font(.system(size: 12))
        .lineLimit(1...5)
        .focused($isOtherFocused)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(
            maxWidth : .infinity,
            minHeight: Self.fieldHeight,
            alignment: .leading
        )
        .background(
            Color.primary.opacity(isOtherFocused ? 0.07 : 0.05),
            in: shape
        )
        .overlay {
            if isOtherFocused { shape.strokeBorder(accent) }
        }
        .onSubmit {
            submitQuestionIfValid(allowsMultiple: allowsMultiple)
        }
    }

    private func compiledOutcomePill(_ label: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: interaction.compactSymbolName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(headerIconColor)

            Text(label)
                .font(
                    .system(
                        size  : 11.5,
                        weight: .medium
                    )
                )
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            Color.primary.opacity(0.045),
            in: Capsule()
        )
    }

    private func toggleOption(
        _ id          : String,
        allowsMultiple: Bool
    ) {
        if allowsMultiple {
            if selectedOptionIDs.contains(id) {
                selectedOptionIDs.remove(id)
            } else {
                selectedOptionIDs.insert(id)
            }
        } else {
            selectedOptionIDs = [id]
        }
    }

    private func submitQuestionIfValid(allowsMultiple: Bool) {
        let chosen = allowsMultiple
            ? Array(selectedOptionIDs).sorted()
            : selectedOptionIDs.first.map { [$0] } ?? []
        let custom = trimmedOther.isEmpty ? nil : trimmedOther
        guard !chosen.isEmpty || custom != nil else { return }

        onAction(
            .submitQuestion(
                interactionID: interaction.id,
                optionIDs    : chosen,
                otherText    : custom
            )
        )
    }
}
#endif
