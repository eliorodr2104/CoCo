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
                .font(.system(size: 12, weight: .medium))
                .rotationEffect(.degrees(Double(turns) * 360))
                .opacity(isBusy ? 0.5 : 1)
                .frame(width: SettingsRowMetrics.toolbarHeight, height: SettingsRowMetrics.toolbarHeight)
                .contentShape(Circle())
                .glassEffect(.regular.interactive(!isBusy), in: .circle)
        }
        .buttonStyle(SteadyButtonStyle())
        .disabled(isBusy)
        .help("Refresh Providers")
        .task(id: isBusy) {
            while isBusy, !reducesMotion, !Task.isCancelled {
                withAnimation(.linear(duration: Self.turn)) { turns += 1 }
                try? await Task.sleep(for: .seconds(Self.turn))
            }
        }
        .accessibilityLabel("Refresh Providers")
        .accessibilityValue(isBusy ? "In progress" : "")
    }
}
#endif
