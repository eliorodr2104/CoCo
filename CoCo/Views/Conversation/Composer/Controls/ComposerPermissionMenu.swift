#if os(macOS)
import SwiftUI

/// ComposerPermissionMenu chooses how much the agent may do before it asks. It names the mode only when it is not the
/// one sessions begin in.
struct ComposerPermissionMenu: View {

    let modes    : PermissionModes
    let chosen   : String?
    let isEnabled: Bool
    let onChoose : (String) -> Void

    @State
    private var isHovered: Bool = false

    var body: some View {
        let shown = chosen ?? modes.resting
        let title = modes.title(of: shown)

        Menu {
            Section("Permissions") {
                ForEach(modes.offered) { mode in
                    Toggle(isOn: Binding(get: { mode.id == shown }, set: { _ in onChoose(mode.id) })) {
                        Text(mode.title)
                        if let detail = mode.detail {
                            Text(detail)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "hand.raised")
                    .foregroundStyle(.primary)

                if shown != modes.initial {
                    Text(title)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(Color(ComposerBox.quietLabel))
                        .frame(maxWidth: 140)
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
        .help("Permissions: \(title)")
        .accessibilityLabel("Permissions")
        .accessibilityValue(title)
    }
}
#endif
