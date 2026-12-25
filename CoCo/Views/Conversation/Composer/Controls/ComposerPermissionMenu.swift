#if os(macOS)
import SwiftUI

/// ComposerPermissionMenu chooses how much the agent may do before it asks. The mode sessions begin in is its icon
/// alone; another one has a word and the theme's colour too.
struct ComposerPermissionMenu: View {

    let modes    : PermissionModes
    let chosen   : String?
    let isEnabled: Bool
    let onChoose : (String) -> Void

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

        Menu {
            Section("Permissions") {
                ForEach(modes.offered) { mode in
                    Toggle(isOn: Binding(get: { mode.id == shown.id }, set: { _ in onChoose(mode.id) })) {
                        // An agent's own names are kept whole here: cut, two of them could read the same.
                        Label(mode.short ?? mode.title, systemImage: mode.symbolName)
                            // A menu leaves the icons out otherwise.
                            .labelStyle(.titleAndIcon)
                        if let summary = mode.summary {
                            Text(summary)
                        }
                    }
                    // In the accent the icon would be gone in the row the pointer is on, which has it for a ground. In
                    // none, the menu gives it the colour of the words.
                    .tint(nil)
                    .help(mode.detail ?? mode.title)
                    .accessibilityLabel([mode.title, mode.detail].compactMap(\.self).joined(separator: ", "))
                }
            }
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
                .secondary.opacity(isHovered ? 0.16 : 0),
                in: ComposerBox.controlShape
            )
            .contentShape(ComposerBox.controlShape)
            .animation(reducesMotion ? nil : .spring(duration: 0.28, bounce: 0.12), value: shown.id)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .opacity(isEnabled ? 1 : 0.5)
        .disabled(!isEnabled)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(["Permissions: \(shown.title)", shown.detail].compactMap(\.self).joined(separator: "\n"))
        .accessibilityLabel("Permissions")
        .accessibilityValue([shown.title, shown.detail].compactMap(\.self).joined(separator: ", "))
    }
}
#endif
