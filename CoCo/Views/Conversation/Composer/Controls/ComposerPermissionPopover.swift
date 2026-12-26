#if os(macOS)
import SwiftUI

/// ComposerPermissionPopover lists how much the agent may do before it asks, inside a Liquid Glass panel of the
/// composer. Each mode has its own line on what it lets the agent do.
struct ComposerPermissionPopover: View {

    static let width: CGFloat = 340

    private static let headerHeight: CGFloat = 26
    private static let longest     : CGFloat = 320

    let modes    : PermissionModes
    let chosen   : String?
    let maxWidth : CGFloat
    let maxHeight: CGFloat
    let onChoose : (String) -> Void
    let onClose  : () -> Void

    /// The row the arrow keys are on, once they are used: the first of them starts from the mode in use.
    @State
    private var highlighted: Int?

    @FocusState
    private var isFocused: Bool

    private var shown: String {
        chosen ?? modes.resting
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 0
        ) {
            Text("Permissions")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color(ComposerBox.quietLabel))
                .padding(.leading, ComposerPopoverRowStyle.inset + 10)
                .frame(height: Self.headerHeight, alignment: .bottomLeading)
                .accessibilityAddTraits(.isHeader)

            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    VStack(spacing: 2) {
                        ForEach(Array(modes.offered.enumerated()), id: \.element.id) { index, mode in
                            row(mode, isHighlighted: highlighted == index)
                                .id(index)
                        }
                    }
                    .padding(ComposerPopoverRowStyle.inset)
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: highlighted) {
                    proxy.scrollTo(highlighted)
                }
            }
            .frame(maxHeight: min(max(maxHeight - Self.headerHeight, 60), Self.longest))
            .fixedSize(
                horizontal: false,
                vertical  : true
            )
        }
        .frame(width: min(Self.width, max(maxWidth, 160)))
        .fixedSize(
            horizontal: false,
            vertical  : true
        )
        // Editing focus: the plain kind needs the system's keyboard navigation turned on.
        .focusable(interactions: .edit)
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(keys: [.upArrow, .downArrow, .return, .space]) { press in
            handle(press.key)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Permissions")
        .accessibilityAddTraits(.isModal)
        .task {
            isFocused = true
        }
    }

    private func handle(_ key: KeyEquivalent) -> KeyPress.Result {
        let current = highlighted ?? modes.offered.firstIndex { $0.id == shown }
        switch key {
        case .upArrow, .downArrow:
            guard !modes.offered.isEmpty else { return .ignored }

            highlighted = ComposerProjectPopover.row(
                after  : current,
                step   : key == .downArrow ? 1 : -1,
                through: modes.offered.count - 1
            )
        default:
            guard let current, modes.offered.indices.contains(current) else { return .ignored }

            choose(modes.offered[current])
        }
        return .handled
    }

    private func choose(_ mode: PermissionMode) {
        if mode.id != shown { onChoose(mode.id) }
        onClose()
    }

    private func row(
        _ mode       : PermissionMode,
        isHighlighted: Bool
    ) -> some View {
        let isChosen = mode.id == shown

        return Button {
            choose(mode)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: mode.symbolName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    // The icons are not as wide as each other, and the words should line up.
                    .frame(width: 18)

                VStack(
                    alignment: .leading,
                    spacing  : 1
                ) {
                    // An agent's own names are kept whole here: cut, two of them could read the same.
                    Text(mode.short ?? mode.title)
                        .font(.system(size: 12.5, weight: isChosen ? .semibold : .medium))
                        .foregroundStyle(.primary)

                    if let summary = mode.summary {
                        Text(summary)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color(ComposerBox.quietLabel))
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(
                    horizontal: false,
                    vertical  : true
                )

                Spacer(minLength: 8)

                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tint)
                    .opacity(isChosen ? 1 : 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .contentShape(ComposerPopoverRowStyle.shape)
        }
        .buttonStyle(ComposerPopoverRowStyle(isHighlighted: isHighlighted))
        .help(mode.detail ?? mode.title)
        .accessibilityLabel([mode.title, mode.detail].compactMap(\.self).joined(separator: ", "))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
#endif
