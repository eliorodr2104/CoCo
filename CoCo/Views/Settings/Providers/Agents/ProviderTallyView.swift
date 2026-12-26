#if os(macOS)
import SwiftUI

/// The list of agents in one line: a light for each that is connected, and how many wait or are not there.
struct ProviderTallyView: View {

    /// The same with nothing to count, for the card under it to stay where it is.
    private static let height: CGFloat = 24

    let tally: ProviderTally

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 12) {
            count(tally.notFound, "not installed", color: nil)
            count(tally.attention, tally.attention == 1 ? "needs attention" : "need attention", color: .orange)
            count(tally.ready, "ready", color: .green)
            if tally.connected > 0 {
                connected
                    .transition(.opacity)
            }
        }
        .frame(height: Self.height)
        .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: tally)
        .accessibilityElement(children: .combine)
    }

    private var connected: some View {
        HStack(spacing: 8) {
            ProviderLights(count: tally.connected)
                .fixedSize()
            Text("\(tally.connected) connected")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(Color.green.legible(in: colorScheme, on: theme, tint: 0.12))
                .contentTransition(.numericText())
                .fixedSize()
        }
        .padding(.horizontal, 10)
        .frame(height: Self.height)
        .background(.green.opacity(0.12), in: Capsule())
        .overlay { Capsule().strokeBorder(.green.opacity(0.28)) }
    }

    @ViewBuilder
    private func count(
        _ number: Int,
        _ words : String,
        color   : Color?
    ) -> some View {
        if number > 0 {
            HStack(spacing: 5) {
                SettingsStatusDot(color: color)
                    .scaleEffect(0.8)
                Text("\(number) \(words)")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(SettingsInk.quiet)
                    .contentTransition(.numericText())
                    .fixedSize()
            }
            .transition(.opacity)
        }
    }
}
#endif
