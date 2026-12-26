#if os(macOS)
import SwiftUI

/// Looks for the agents again, from the window's toolbar. Its arrow goes round until they are found, and always
/// ends upright.
struct ProviderRefreshButton: View {

    private static let turn = 0.8

    let isBusy: Bool
    let action: () -> Void

    @State
    private var turns = 0

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.clockwise")
                // Only the arrow: `withAnimation` would take along whatever else is laid out with it, and have the
                // whole item slide to its place in the toolbar.
                .animation(.linear(duration: Self.turn)) { $0.rotationEffect(.degrees(Double(turns) * 360)) }
        }
        .buttonStyle(ToolbarGlassButtonStyle())
        .glassEffect(.regular.interactive(!isBusy), in: .circle)
        .disabled(isBusy)
        .help("Refresh Providers")
        .task(id: isBusy) {
            while isBusy, !reducesMotion, !Task.isCancelled {
                turns += 1
                try? await Task.sleep(for: .seconds(Self.turn))
            }
        }
        .accessibilityLabel("Refresh Providers")
        .accessibilityValue(isBusy ? "In progress" : "")
    }
}
#endif
