#if os(macOS)
import SwiftUI

/// Actions emitted by an `AgentInteractionBubbleView` inside the transcript.
nonisolated enum AgentInteractionAction: Sendable, Equatable {
    case choosePermission(interactionID: UUID, optionID: String?)
    /// Answers this once and saves a rule of CoCo's own for the next time.
    case rememberPermission(interactionID: UUID, decision: ProviderPermissionRule.Decision)
    case submitQuestion(interactionID: UUID, optionIDs: [String], otherText: String?)
    case cancel(interactionID: UUID)
    case toggleCollapse(interactionID: UUID)
}

/// Tailless agent-side bubble for permission requests and multiple-choice questions.
///
/// While pending, users answer or approve directly inside the transcript. Once resolved it stays, lit once in
/// green or red and read-only, until the person folds it into a tool-style row, which opens it again.
struct AgentInteractionBubbleView: View {

    /// Where the keyboard is in a question.
    private enum Stop: Hashable {
        case option(Int)
        case other
    }

    let interaction   : AgentInteraction
    let style         : TranscriptStyle
    let onAction      : (AgentInteractionAction) -> Void
    /// Off on a card that is a ground already.
    var showsGround    = true
    var onHeightChange: ((CGFloat) -> Void)?
    /// Told where the words that can be taken into the message are, and asked to put some there.
    var onPlacePart   : (InteractionPart) -> Void = { _ in }
    var onAddPart     : (InteractionPart) -> Void = { _ in }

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

    /// Counts the answers given here, each of which sets off the light.
    @State
    private var answers = 0

    @FocusState
    private var stop: Stop?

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
            if interaction.isResolved {
                Button(action: fold) {
                    header
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerStyle(.link)
                .help("Fold into one line.")
                .accessibilityHint("Folds into one line.")
                .accessibilityInputLabels(["Fold", interaction.headingText])
            } else {
                header
            }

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
            // What is empty between the parts folds it too. They are over this, and keep their presses, drags and menus.
            if interaction.isResolved {
                Button(action: fold) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerStyle(.link)
                .focusable(false)
                .accessibilityHidden(true)
            }
        }
        .background {
            // Only as it comes in, not when it is scrolled back to.
            if interaction.isPending, Date.now.timeIntervalSince(interaction.createdAt) < 2 {
                RequestLight(color: headerIconColor)
            }
        }
        .background(Color(style.theme.surfaceColorName).opacity(showsGround ? 1 : 0), in: CoCoRadii.shape(CoCoRadii.card))
        .overlay {
            // What the light leaves behind. Only its strength is animated: its shape has to stay on the card's
            // edge as the answer changes the card's height.
            CoCoRadii.shape(CoCoRadii.card)
                .strokeBorder(headerIconColor, lineWidth: 1)
                .animation(.easeOut(duration: 0.5)) { $0.opacity(outcomeStrength) }
                .allowsHitTesting(false)
        }
        .coordinateSpace(.named(InteractionPart.space))
        .background {
            NeonEdge(color: headerIconColor, radius: CoCoRadii.card, trigger: answers)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            let rounded = newHeight.rounded(.up)
            guard rounded > 0, abs(rounded - lastReportedHeight) > 0.5 else { return }

            lastReportedHeight = rounded
            onHeightChange?(rounded)
        }
        .onChange(of: interaction.resolution) { old, new in
            guard old == nil, let new, new != .cancelled else { return }

            answers += 1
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

            if interaction.isPending, interaction.canRemember, case .permission(_, _, _, _, let options) = interaction.kind {
                rememberMenu(options: options)
            }

            if interaction.isResolved {
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(quiet)
                    .frame(width: 24, height: 20)
                    .accessibilityHidden(true)
            }
        }
        // The chevron comes with the answer, and the card keeps its height.
        .frame(height: 20)
    }

    private func fold() {
        onAction(.toggleCollapse(interactionID: interaction.id))
    }

    /// CoCo's own rule, apart from what the agent offers to remember by itself.
    private func rememberMenu(options: [ProviderPermissionOption]) -> some View {
        Menu("Remember for this project…") {
            if options.narrowest(for: .allow) != nil {
                Button("Always Allow This Action") {
                    onAction(.rememberPermission(interactionID: interaction.id, decision: .allow))
                }
            }
            if options.narrowest(for: .deny) != nil {
                Button("Always Deny This Action") {
                    onAction(.rememberPermission(interactionID: interaction.id, decision: .deny))
                }
            }
        }
        // As a plain button it keeps the font and the colour, which a borderless menu does not.
        .menuStyle(.button)
        .buttonStyle(.plain)
        .font(.system(size: 11))
        .foregroundStyle(quiet)
        .fixedSize()
        .help("Answers now and saves a rule for this same action on the same target. You can revoke it in Settings.")
    }

    /// How much of its colour the card keeps on its edge once answered.
    private var outcomeStrength: Double {
        switch interaction.resolution {
        case .approved, .answered, .denied: 0.45
        case .cancelled, nil:               0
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
                    .interactionPart(part("prompt", interaction.promptText, kind: .command), onPlace: onPlacePart, onAdd: onAddPart)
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
                    .contentShape(Rectangle())
                    .interactionPart(part("prompt", interaction.promptText), onPlace: onPlacePart, onAdd: onAddPart)
            }

            if let detail = interaction.detailText, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(quiet)
                    .fixedSize(
                        horizontal: false,
                        vertical  : true
                    )
                    .contentShape(Rectangle())
                    .interactionPart(part("detail", detail), onPlace: onPlacePart, onAdd: onAddPart)
            }
        }
    }

    private func part(
        _ id  : String,
        _ text: String,
        kind  : MessageQuote.Kind = .excerpt
    ) -> InteractionPart {
        InteractionPart(id: id, text: text, kind: kind, radius: Self.innerRadius)
    }

    /// What is pressed to answer, and, in the same room, what was answered: a card that changed height by a few
    /// points under the pointer would look like a fault.
    private func answerBar(outcome: String?, @ViewBuilder buttons: () -> some View) -> some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            buttons()
        }
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .opacity(outcome == nil ? 1 : 0)
        .disabled(outcome != nil)
        .accessibilityHidden(outcome != nil)
        .overlay(alignment: .trailing) {
            // Only says how it went: a press on it is one on the card.
            if let outcome { compiledOutcomePill(outcome).allowsHitTesting(false) }
        }
        .padding(.top, 2)
    }

    private func permissionSection(options: [ProviderPermissionOption]) -> some View {
        answerBar(outcome: interaction.outcomeSummary) {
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

            // What refuses first and what allows last, with the least of it filled, where a dialog has its
            // main button. What allows for good is never filled, wherever the agent puts it.
            let main = interaction.primaryOption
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
                }
            }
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
            // By place: the agent named them, and may have named two alike.
            ForEach(options.indices, id: \.self) { index in
                optionRow(
                    options[index],
                    at            : index,
                    isSelected    : interaction.isResolved
                        ? resolvedSelection.contains(options[index].id)
                        : selectedOptionIDs.contains(options[index].id),
                    allowsMultiple: allowsMultiple
                )
            }

            if allowsOther {
                otherAnswerField(prompt: options.count > 1 ? "Other answer…" : "Your answer…", answer: resolvedOther)
            }
        }
        .onChange(of: trimmedOther) {
            // One answer is one: what is written takes the place of what was chosen.
            if !allowsMultiple, !trimmedOther.isEmpty { selectedOptionIDs = [] }
        }
        .onKeyPress(.escape) {
            guard interaction.isPending else { return .ignored }

            skip()
            return .handled
        }
        // How a text field passes the same key on.
        .onExitCommand(perform: interaction.isPending ? { skip() } : nil)

        answerBar(outcome: interaction.isPending ? nil : interaction.resolution == .cancelled ? "Skipped" : "Submitted") {
            Button("Skip", action: skip)
            .buttonStyle(.bordered)
            .tint(.primary)

            Button {
                submitQuestionIfValid()
            } label: {
                Text("Submit")
                    .foregroundStyle(prominentLabel)
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
            .disabled(selectedOptionIDs.isEmpty && trimmedOther.isEmpty)
        }
    }

    private func optionRow(
        _ option      : AgentInteraction.ChoiceOption,
        at index      : Int,
        isSelected    : Bool,
        allowsMultiple: Bool
    ) -> some View {
        InteractionOptionRow(
            option        : option,
            isSelected    : isSelected,
            allowsMultiple: allowsMultiple,
            isReadOnly    : interaction.isResolved,
            radius        : Self.innerRadius,
            accent        : accent
        ) {
            toggleOption(option.id, allowsMultiple: allowsMultiple)
        }
        .focusable(interaction.isPending)
        .focused($stop, equals: .option(index))
        .contentShape(.focusEffect, CoCoRadii.shape(Self.innerRadius))
        .onKeyPress(keys: [.upArrow, .downArrow, .space, .return]) { press in
            handle(press.key, at: index)
        }
        .interactionPart(
            part("option.\(index)", [option.label, option.detail].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " — ")),
            onPlace: onPlacePart,
            onAdd  : onAddPart
        )
    }

    /// Stays where it is once answered, with what was written, or faint if nothing was.
    private func otherAnswerField(prompt: String, answer: String?) -> some View {
        // A capsule while it is one line high, which opens downwards as more is written.
        let shape = CoCoRadii.shape(Self.fieldHeight / 2)

        return Group {
            // What was answered is read, not written, and a disabled field would fade it.
            if let answer {
                Text(answer)
                    .foregroundStyle(.primary)
            } else if interaction.isResolved {
                // What was written and not sent, as an option was chosen after it, is not shown as an answer.
                Text(prompt)
                    .foregroundStyle(.tertiary)
            } else {
                TextField(prompt, text: $otherText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .focused($stop, equals: .other)
                    .onSubmit {
                        submitQuestionIfValid()
                    }
            }
        }
        .font(.system(size: 12))
        .lineLimit(1...5)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(
            maxWidth : .infinity,
            minHeight: Self.fieldHeight,
            alignment: .leading
        )
        .background(
            answer == nil ? Color.primary.opacity(interaction.isResolved ? 0.02 : stop == .other ? 0.07 : 0.05) : headerIconColor.opacity(0.18),
            in: shape
        )
        .overlay {
            if stop == .other { shape.strokeBorder(accent) }
        }
        .overlay {
            if let answer {
                Color.clear
                    .contentShape(shape)
                    .interactionPart(part("other", answer), onPlace: onPlacePart, onAdd: onAddPart)
            }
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
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background(
            headerIconColor.opacity(interaction.resolution == .cancelled ? 0.06 : 0.14),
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

    /// Up and Down go from answer to answer, and choose it where there is one to choose, as radio buttons do. Space
    /// chooses, and Return submits.
    private func handle(_ key: KeyEquivalent, at index: Int) -> KeyPress.Result {
        guard interaction.isPending,
              case .question(_, _, let options, let allowsMultiple, let allowsOther) = interaction.kind,
              options.indices.contains(index) else { return .ignored }

        switch key {
        case .upArrow, .downArrow:
            let next = index + (key == .downArrow ? 1 : -1)
            if options.indices.contains(next) {
                stop = .option(next)
                if !allowsMultiple { selectedOptionIDs = [options[next].id] }
            } else if next == options.count, allowsOther {
                stop = .other
            }
        case .space:
            toggleOption(options[index].id, allowsMultiple: allowsMultiple)
        default:
            if selectedOptionIDs.isEmpty, trimmedOther.isEmpty {
                toggleOption(options[index].id, allowsMultiple: allowsMultiple)
            }
            submitQuestionIfValid()
        }
        return .handled
    }

    private func skip() {
        onAction(.cancel(interactionID: interaction.id))
    }

    private func submitQuestionIfValid() {
        guard interaction.isPending, case .question(_, _, let options, let allowsMultiple, _) = interaction.kind else { return }

        // In the order they were offered.
        let chosen = options.map(\.id).filter(selectedOptionIDs.contains)
        let custom = trimmedOther.isEmpty || !allowsMultiple && !chosen.isEmpty ? nil : trimmedOther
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
