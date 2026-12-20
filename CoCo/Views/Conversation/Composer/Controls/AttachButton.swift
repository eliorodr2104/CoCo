#if os(macOS)
import SwiftUI

/// AttachButton renders the paperclip control at the start of the composer box's bottom row.
struct AttachButton: View {

    let action: () -> Void

    @State
    private var isHovered: Bool = false

    var body: some View {
        let side = ComposerBox.controlHeight
        Button(action: action) {
            Image(systemName: "paperclip")
                .font(
                    .system(
                        size  : 15,
                        weight: .regular
                    )
                )
                .foregroundStyle(.primary)
                .frame(
                    width : side,
                    height: side
                )
                .background(
                    .quaternary.opacity(isHovered ? 0.5 : 0),
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { hovering in
            isHovered = hovering
        }
        .help("Attach Files…")
        .accessibilityLabel("Attach Files…")
    }
}

extension ComposerBar {

    /// Shows the paperclip button running `choose` at the leading edge of the control row.
    func attachesFiles(_ choose: (() -> Void)?) -> ComposerBar {
        var copy         = self
        copy.fileChooser = choose
        return copy
    }
}
#endif
