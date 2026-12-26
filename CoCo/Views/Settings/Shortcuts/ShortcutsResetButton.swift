#if os(macOS)
import SwiftUI

/// Gives every shortcut its default back, from the window's toolbar. Off while they all have it.
struct ShortcutsResetButton: View {

    let isEnabled: Bool
    let action   : () -> Void

    var body: some View {
        Button("Reset All Shortcuts", systemImage: "arrow.counterclockwise", action: action)
            .buttonStyle(ToolbarGlassButtonStyle())
            .glassEffect(.regular.interactive(isEnabled), in: .circle)
            .disabled(!isEnabled)
            .help("Reset All Shortcuts")
    }
}
#endif
