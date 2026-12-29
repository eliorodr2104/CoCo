#if os(macOS)
import SwiftUI

/// One answer to an agent's question: a plain rounded row, which fills in once chosen.
struct InteractionOptionRow: View {

    let option        : AgentInteraction.ChoiceOption
    let isSelected    : Bool
    let allowsMultiple: Bool
    let isReadOnly    : Bool
    let radius        : CGFloat
    let accent        : Color
    let onTap         : () -> Void

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @State
    private var isHovered = false

    /// Once answered, what was chosen is in green, as the answer's own mark.
    private var tone: Color {
        isReadOnly ? .green : accent
    }

    private var isFaint: Bool {
        isReadOnly && !isSelected
    }

    private var symbolName: String {
        switch (allowsMultiple, isSelected) {
        case (true, true)  : "checkmark.square.fill"
        case (true, false) : "square"
        case (false, true) : "checkmark.circle.fill"
        case (false, false): "circle"
        }
    }

    private var fill: Color {
        if isSelected { return tone.opacity(isHovered ? 0.24 : 0.18) }

        return .primary.opacity(isReadOnly ? 0.02 : isHovered ? 0.1 : 0.05)
    }

    var body: some View {
        // What was answered is read, not pressed, and a disabled button would fade it.
        if isReadOnly {
            row
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            Button(action: onTap) { row }
                .buttonStyle(.plain)
                .pointerStyle(.link)
                .onHover { isHovered = $0 }
                .animation(reducesMotion ? nil : .easeOut(duration: 0.14), value: isHovered)
                .animation(reducesMotion ? nil : .snappy(duration: 0.22), value: isSelected)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    private var row: some View {
        HStack(
            alignment: .firstTextBaseline,
            spacing  : 9
        ) {
            Image(systemName: symbolName)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(isSelected ? tone : .secondary)

            VStack(
                alignment: .leading,
                spacing  : 2
            ) {
                Text(option.label)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isFaint ? .secondary : .primary)

                if let detail = option.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.primary.opacity(isFaint ? 0.5 : 0.66))
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(fill, in: CoCoRadii.shape(radius))
        .contentShape(CoCoRadii.shape(radius))
    }
}
#endif
