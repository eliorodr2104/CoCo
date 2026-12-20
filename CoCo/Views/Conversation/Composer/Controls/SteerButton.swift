#if os(macOS)
import SwiftUI

/// SteerButton sends the current text-only draft into an active response turn via Shift-Command-Return.
struct SteerButton: View {

    let recipient: String
    let action   : () -> Void

    var body: some View {
        Button(action: action) {
            Label(
                "Steer",
                systemImage: "arrow.turn.down.right"
            )
            .font(
                .system(
                    size  : 12.5,
                    weight: .medium
                )
            )
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .keyboardShortcut(
            .return,
            modifiers: [.command, .shift]
        )
        .help("Add this message to \(recipient)’s current response, without waiting for it to end.")
        .accessibilityLabel("Steer \(recipient)’s Current Response")
    }
}
#endif
