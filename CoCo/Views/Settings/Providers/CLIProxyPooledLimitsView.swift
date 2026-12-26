#if os(macOS)
import SwiftUI

/// Renders T3 Code–style pooled quota cards grouped by provider and rolling window (`Session`, `Weekly`, etc.),
/// showing pooled `% left`, next replenishment delta (`+2% in 2h 28m`), and a horizontal per-account tile strip.
struct CLIProxyPooledLimitsView: View {

    let groups: [CLIProxyPooledLimits.ProviderGroup]
    var now   : Date = .now

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        if let provider = group.modelProvider {
                            ProviderIcon(provider: provider, size: 15, showsBadge: false)
                        } else {
                            Image(systemName: "server.rack")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(SettingsInk.quiet)
                        }
                        Text(group.title)
                            .font(.system(size: 13, weight: .semibold))
                    }

                    ForEach(group.windows) { window in
                        windowCard(window)
                    }
                }
            }
        }
        .settingsBlock()
    }

    private func windowCard(_ window: CLIProxyPooledLimits.WindowPool) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(window.title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsInk.quiet)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(window.remainingFraction.formatted(.percent.precision(.fractionLength(0))))
                        .font(.system(size: 20, weight: .semibold))
                        .monospacedDigit()
                    Text("left")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsInk.quiet)
                }

                if let delta = window.nextRecoveryDeltaFraction,
                   let resetAt = window.nextRecoveryAt,
                   resetAt > now {
                    let pct = delta.formatted(.percent.precision(.fractionLength(0)))
                    let wait = CLIProxyPooledLimits.compactCountdown(until: resetAt, from: now)
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.trianglehead.2.clockwise")
                            .font(.system(size: 9, weight: .medium))
                        Text("+\(pct) in \(wait)")
                            .font(.system(size: 10.5))
                            .monospacedDigit()
                    }
                    .foregroundStyle(SettingsInk.quiet)
                    .help("Next replenishment at \(resetAt.formatted(date: .abbreviated, time: .shortened))")
                }
            }
            .frame(minWidth: 108, alignment: .leading)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(window.slots) { slot in
                        CLIProxyPooledAccountTile(slot: slot, compact: false, now: now)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
    }
}
#endif
