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
/// While pending, users answer or approve directly inside the transcript. Once resolved, the bubble
/// remains visible in a compiled read-only state below a tool-style disclosure row that collapses
/// or re-expands this card.
struct AgentInteractionBubbleView: View {

    let interaction   : AgentInteraction
    let style         : TranscriptStyle
    let onAction      : (AgentInteractionAction) -> Void
    var onHeightChange: ((CGFloat) -> Void)?

    private static let padding: CGFloat = 12
    /// Boxes and choices nest in the card's corners, as a tool card's boxes do.
    private static let innerRadius = CoCoRadii.concentric(
        outer  : CoCoRadii.card,
        padding: padding,
        min    : CoCoRadii.mini
    )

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

    private var borderColor: Color {
        if interaction.isResolved {
            return Color.primary.opacity(0.09)
        }
        return interaction.isPermission
            ? .orange.opacity(0.32)
            : accent.opacity(0.32)
    }

    private var fillColor: Color {
        Color(style.theme.surfaceColorName).opacity(interaction.isResolved ? 0.6 : 1)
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
        .background(
            fillColor,
            in: RoundedRectangle(
                cornerRadius: CoCoRadii.card,
                style       : .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: CoCoRadii.card,
                style       : .continuous
            )
            .strokeBorder(
                borderColor,
                lineWidth: 1
            )
        }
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
        HStack(spacing: ToolCardMetrics.iconGap) {
            Image(systemName: interaction.headerSymbolName)
                .font(
                    .system(
                        size  : 12.5,
                        weight: .semibold
                    )
                )
                .foregroundStyle(headerIconColor)
                .frame(width: ToolCardMetrics.icon)

            Text(interaction.headingText)
                .font(
                    .system(
                        size  : 12,
                        weight: .semibold
                    )
                )
                .foregroundStyle(interaction.isResolved ? .secondary : .primary)

            if case .question(_, _, _, true, _) = interaction.kind, interaction.isPending {
                Text("Select one or more")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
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
                        in: RoundedRectangle(
                            cornerRadius: Self.innerRadius,
                            style       : .continuous
                        )
                    )
            } else {
                Text(interaction.promptText)
                    .font(
                        .system(
                            size  : 13,
                            weight: .medium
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
                    .foregroundStyle(.secondary)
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
                .buttonBorderShape(.capsule)
                .controlSize(.small)

                // What refuses first, what allows last, where a dialog has its main button.
                ForEach(options.filter { !$0.allows } + options.filter(\.allows)) { option in
                    if option.allows {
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

                optionRow(
                    option        : option,
                    isSelected    : isSelected,
                    allowsMultiple: allowsMultiple,
                    isReadOnly    : interaction.isResolved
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
        let shape = RoundedRectangle(
            cornerRadius: Self.innerRadius,
            style       : .continuous
        )

        return TextField(
            "Other answer…",
            text: $otherText,
            axis: .vertical
        )
        .textFieldStyle(.plain)
        .font(.system(size: 12))
        .lineLimit(1...5)
        .focused($isOtherFocused)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(
            maxWidth : .infinity,
            alignment: .leading
        )
        .background(
            Color.primary.opacity(0.04),
            in: shape
        )
        .overlay {
            shape.strokeBorder(
                isOtherFocused ? accent : Color.primary.opacity(0.10),
                lineWidth: 1
            )
        }
        .onSubmit {
            submitQuestionIfValid(allowsMultiple: allowsMultiple)
        }
    }

    private func optionRow(
        option        : AgentInteraction.ChoiceOption,
        isSelected    : Bool,
        allowsMultiple: Bool,
        isReadOnly    : Bool,
        onTap         : @escaping () -> Void
    ) -> some View {
        let indicatorName: String = if allowsMultiple {
            isSelected ? "checkmark.square.fill" : "square"
        } else {
            isSelected ? "checkmark.circle.fill" : "circle"
        }
        let indicatorColor: Color = if isSelected {
            isReadOnly ? .green : accent
        } else {
            .secondary.opacity(0.65)
        }

        let rowFill: Color = if isSelected {
            (isReadOnly ? Color.green : accent).opacity(0.14)
        } else {
            Color.primary.opacity(isReadOnly ? 0.015 : 0.04)
        }

        let rowBorder: Color = if isSelected {
            (isReadOnly ? Color.green : accent).opacity(0.45)
        } else {
            Color.primary.opacity(isReadOnly ? 0.05 : 0.10)
        }

        return Button {
            guard !isReadOnly else { return }
            onTap()
        } label: {
            HStack(
                alignment: .top,
                spacing  : 9
            ) {
                Image(systemName: indicatorName)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(indicatorColor)
                    .padding(.top, 1)

                VStack(
                    alignment: .leading,
                    spacing  : 2
                ) {
                    Text(option.label)
                        .font(
                            .system(
                                size  : 12.5,
                                weight: isSelected ? .semibold : .regular
                            )
                        )
                        .foregroundStyle(
                            isReadOnly && !isSelected ? .tertiary : .primary
                        )
                        .fixedSize(
                            horizontal: false,
                            vertical  : true
                        )

                    if let detail = option.detail, !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 11.5))
                            .foregroundStyle(
                                isReadOnly && !isSelected ? .quaternary : .secondary
                            )
                            .fixedSize(
                                horizontal: false,
                                vertical  : true
                            )
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(
                maxWidth : .infinity,
                alignment: .leading
            )
            .background(
                rowFill,
                in: RoundedRectangle(
                    cornerRadius: Self.innerRadius,
                    style       : .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: Self.innerRadius,
                    style       : .continuous
                )
                .strokeBorder(
                    rowBorder,
                    lineWidth: 1
                )
            }
            .contentShape(
                RoundedRectangle(
                    cornerRadius: Self.innerRadius,
                    style       : .continuous
                )
            )
        }
        .buttonStyle(.plain)
        .disabled(isReadOnly)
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
