#if os(macOS)
import SwiftUI

/// The steps side by side, with a line that fills from one to the next.
struct ProviderStepStrip: View {

    let steps: [ProviderStep]

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if index > 0 {
                    line(isFilled: steps[index - 1].state == .done)
                }
                HStack(spacing: 7) {
                    ProviderStepMarker(number: index + 1, state: step.state)
                    Text(step.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(step.state == .upcoming ? SettingsInk.quiet : .primary)
                        .fixedSize()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(index + 1), \(step.title)")
                .accessibilityValue(step.state.words)
            }
        }
        .animation(reducesMotion ? nil : .smooth(duration: 0.4), value: steps)
    }

    private func line(isFilled: Bool) -> some View {
        Capsule()
            .fill(Color.primary.opacity(0.12))
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(Color.green.legible(in: colorScheme, on: theme).opacity(0.6))
                    .scaleEffect(x: isFilled ? 1 : 0, anchor: .leading)
            }
            .frame(height: 1.5)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}
#endif
