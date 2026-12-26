#if os(macOS)
import SwiftUI

/// Compact single-line pooled quota strip for `UsageHomeView` matching CoCo's quiet `usageCaption()` look.
struct CLIProxyHomeLimitsStrip: View {

    let groups: [CLIProxyPooledLimits.ProviderGroup]
    var now   : Date = .now

    var body: some View {
        let windows = groups.flatMap { group in
            group.windows.prefix(2).map { (groupTitle: group.title, window: $0) }
        }
        HStack(spacing: 18) {
            Text("CLIProxyAPI")
                .usageCaption()

            ForEach(windows.prefix(3), id: \.window.id) { entry in
                let window = entry.window
                let tooltip = Self.tooltip(for: window, groupTitle: entry.groupTitle, now: now)
                HStack(spacing: 7) {
                    Text(groups.count > 1 ? "\(entry.groupTitle) \(window.title)" : window.title)
                        .usageCaption()

                    miniAccountBar(slots: window.slots)

                    Text("\(window.remainingFraction.formatted(.percent.precision(.fractionLength(0)))) left")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()

                    if let delta = window.nextRecoveryDeltaFraction,
                       let resetAt = window.nextRecoveryAt,
                       resetAt > now {
                        let pct = delta.formatted(.percent.precision(.fractionLength(0)))
                        let wait = CLIProxyPooledLimits.compactCountdown(until: resetAt, from: now)
                        Text("+\(pct) in \(wait)")
                            .usageCaption()
                            .monospacedDigit()
                    }
                }
                .help(tooltip)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(height: 16, alignment: .leading)
    }

    private func miniAccountBar(slots: [CLIProxyPooledLimits.AccountSlot]) -> some View {
        HStack(spacing: 2) {
            ForEach(slots.prefix(8)) { slot in
                let remaining = min(max(slot.remainingFraction, 0), 1)
                Capsule()
                    .fill(.primary.opacity(0.12))
                    .frame(width: slots.count <= 4 ? 16 : 10, height: 3.5)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .frame(width: (slots.count <= 4 ? 16 : 10) * remaining)
                            .usageInk()
                    }
            }
        }
    }

    private static func tooltip(
        for window: CLIProxyPooledLimits.WindowPool,
        groupTitle: String,
        now       : Date
    ) -> String {
        var lines = ["\(groupTitle) · \(window.title): \(window.remainingFraction.formatted(.percent.precision(.fractionLength(0)))) left across \(window.slots.count) account(s)"]
        if let delta = window.nextRecoveryDeltaFraction,
           let resetAt = window.nextRecoveryAt,
           resetAt > now {
            lines.append("Next recovery: +\(delta.formatted(.percent.precision(.fractionLength(0)))) in \(CLIProxyPooledLimits.compactCountdown(until: resetAt, from: now))")
        }
        return lines.joined(separator: "\n")
    }
}
#endif
