#if os(macOS)
import SwiftUI

/// The list of agents in one line.
struct ProviderTallyView: View {

    let tally: ProviderTally

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 12) {
            count(tally.ready, "ready", color: .green)
            count(tally.attention, tally.attention == 1 ? "needs attention" : "need attention", color: .orange)
            count(tally.notFound, "not found", color: nil)
        }
        .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: tally)
        .accessibilityElement(children: .combine)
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
