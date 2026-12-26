#if os(macOS)
import SwiftUI

/// ComposerPermissionMenu chooses how much the agent may do before it asks. The mode sessions begin in is its icon
/// alone; another one has a word and the theme's colour too. The modes are listed in `ComposerPermissionPopover`.
struct ComposerPermissionMenu: View {

    let modes    : PermissionModes
    let chosen   : String?
    let isEnabled: Bool

    @Binding
    var isOpen: Bool

    /// Told where the button is, in global space, as the model's does (`ComposerModelMenu.onPlace`).
    var onPlace: (CGRect) -> Void = { _ in }

    @State
    private var isHovered: Bool = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let shown     = modes.mode(chosen ?? modes.resting)
        let isInitial = shown.id == modes.initial

        Button {
            isOpen.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: shown.symbolName)
                    .fontWeight(.medium)
                    .foregroundStyle(
                        isInitial ? .primary : Color(theme.accentColorName).legible(in: colorScheme, on: theme)
                    )
                    .contentTransition(reducesMotion ? .opacity : .symbolEffect(.replace))
                    // The icons are not as wide as each other, and the model beside them should not move for it.
                    .frame(width: 16)

                if !isInitial {
                    Text(shown.compactTitle)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(Color(ComposerBox.quietLabel))
                        .frame(maxWidth: 110)
                        .transition(.opacity)
                }
            }
            .font(.callout)
            .padding(.horizontal, 8)
            .frame(height: ComposerBox.controlHeight)
            .background(
                ComposerBox.controlLight(isHovered: isHovered, isOpen: isOpen),
                in: ComposerBox.controlShape
            )
            .contentShape(ComposerBox.controlShape)
            .animation(reducesMotion ? nil : .spring(duration: 0.28, bounce: 0.12), value: shown.id)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .opacity(isEnabled ? 1 : 0.5)
        .disabled(!isEnabled)
        .onHover { hovering in
            isHovered = hovering
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            onPlace(frame)
        }
        .onChange(of: isEnabled) {
            if !isEnabled { isOpen = false }
        }
        // As another provider has no modes to choose from.
        .onDisappear {
            isOpen = false
        }
        .help(["Permissions: \(shown.title)", shown.detail].compactMap(\.self).joined(separator: "\n"))
        .accessibilityLabel("Permissions")
        .accessibilityValue([shown.title, shown.detail].compactMap(\.self).joined(separator: ", "))
        .accessibilityHint("Shows how much the agent may do before it asks")
    }
}
#endif
