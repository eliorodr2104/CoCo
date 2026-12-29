#if os(macOS)
import SwiftUI

/// Looks for the agents again, from the window's toolbar. Its arrow goes round until they are found, and always
/// ends upright.
struct ProviderRefreshButton: View {

    let isBusy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.clockwise")
                .modifier(ProviderTurn(isBusy: isBusy))
        }
        .buttonStyle(ToolbarGlassButtonStyle())
        .glassEffect(.regular.interactive(!isBusy), in: .circle)
        .disabled(isBusy)
        .help("Refresh Providers")
        .accessibilityLabel("Refresh Providers")
        .accessibilityValue(isBusy ? "In progress" : "")
    }
}
#endif
