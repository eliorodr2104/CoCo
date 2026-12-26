#if os(macOS)
import SwiftUI

/// Aggregated multi-account capacity summary distinguishing usable, rate-limited,
/// quota-exhausted, authentication-failed, and waiting-for-reset accounts.
struct CLIProxyLimitsSummaryCard: View {

    let summary: CLIProxyLimitsSummary
    var now: Date = .now

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Available capacity")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsInk.quiet)
                    if let capacity = summary.availableCapacityFraction {
                        Text(capacity.formatted(.percent.precision(.fractionLength(0))))
                            .font(.system(size: 20, weight: .semibold))
                            .monospacedDigit()
                    } else {
                        Text("Unknown")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(SettingsInk.quiet)
                    }
                }

                Spacer(minLength: 8)

                if let remainingReq = summary.remainingRequests {
                    countColumn(
                        title: "Requests left",
                        value: Self.formatCount(remainingReq, total: summary.totalRequests)
                    )
                }
                if let remainingTok = summary.remainingTokens {
                    countColumn(
                        title: "Tokens left",
                        value: Self.formatCount(remainingTok, total: summary.totalTokens)
                    )
                }
                if let earliest = summary.earliestResetAt, earliest > now {
                    countColumn(
                        title: "Next reset",
                        value: earliest.formatted(.relative(presentation: .named))
                    )
                }
            }

            if let capacity = summary.availableCapacityFraction {
                let clamped = min(max(capacity, 0), 1)
                let used = 1 - clamped
                Capsule()
                    .fill(Color.primary.opacity(0.1))
                    .frame(height: 5)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule()
                                .fill(ContextRing.color(at: used, in: colorScheme, on: theme))
                                .frame(width: proxy.size.width * clamped)
                        }
                    }
                    .accessibilityLabel("Available pooled capacity \(clamped.formatted(.percent.precision(.fractionLength(0))))")
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 120), spacing: 8)],
                alignment: .leading,
                spacing: 6
            ) {
                statChip("Usable", count: summary.usableAccounts, color: .green)
                if summary.rateLimitedAccounts > 0 {
                    statChip("Rate limited", count: summary.rateLimitedAccounts, color: .orange)
                }
                if summary.quotaExhaustedAccounts > 0 {
                    statChip("Exhausted", count: summary.quotaExhaustedAccounts, color: .red)
                }
                if summary.authenticationFailureAccounts > 0 {
                    statChip("Auth errors", count: summary.authenticationFailureAccounts, color: .red)
                }
                if summary.waitingForResetAccounts > 0 {
                    statChip("Waiting reset", count: summary.waitingForResetAccounts, color: .orange)
                }
                if summary.temporarilyUnavailableAccounts > 0 {
                    statChip("Unavailable", count: summary.temporarilyUnavailableAccounts, color: .orange)
                }
                if summary.disabledAccounts > 0 {
                    statChip("Disabled", count: summary.disabledAccounts, color: .secondary)
                }
                if summary.unknownErrorAccounts > 0 {
                    statChip("Unknown error", count: summary.unknownErrorAccounts, color: .red)
                }
            }
        }
        .settingsBlock()
        .accessibilityElement(children: .contain)
    }

    private func countColumn(title: String, value: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(SettingsInk.quiet)
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
        }
    }

    private func statChip(_ title: String, count: Int, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color == .secondary ? Color.secondary.opacity(0.6) : SettingsInk.word(color, in: colorScheme, on: theme))
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text("\(title): \(count)")
                .font(.system(size: 11.5))
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
        .accessibilityElement(children: .combine)
    }

    private static func formatCount(_ remaining: Double, total: Double?) -> String {
        let remText = UsageWording.tokens(Int(remaining.rounded()))
        guard let total, total > 0 else { return remText }
        return "\(remText) / \(UsageWording.tokens(Int(total.rounded())))"
    }
}
#endif
