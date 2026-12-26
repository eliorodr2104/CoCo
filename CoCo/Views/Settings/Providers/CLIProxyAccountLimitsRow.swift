#if os(macOS)
import SwiftUI

/// Renders one CLIProxyAPI account's health, quota windows, reset timers, and routed models.
struct CLIProxyAccountLimitsRow: View {

    let account: CLIProxyAccountLimits
    var highlightedModelID: String? = nil
    var now: Date = .now

    @State
    private var showsModels = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                SettingsStatusDot(color: healthColor)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(account.displayName)
                            .font(.system(size: 13, weight: .medium))
                        Text(account.providerKey.uppercased())
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(SettingsInk.quiet)
                        if let plan = account.plan {
                            StatusPill(title: plan, color: .primary)
                        }
                        if account.isStaleReading {
                            StatusPill(title: "Stale", color: .orange)
                        }
                    }
                    if let email = account.email, email != account.displayName {
                        Text(email)
                            .font(.system(size: 11.5))
                            .foregroundStyle(SettingsInk.quiet)
                    }
                }
                Spacer(minLength: 8)
                Text(account.health.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(SettingsInk.word(healthColor ?? .secondary, in: colorScheme, on: theme))
            }

            if !account.windows.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(account.windows) { window in
                        quotaWindowRow(window)
                    }
                }
            } else {
                unavailableDetail
            }

            if !account.metrics.isEmpty {
                HStack(spacing: 12) {
                    ForEach(account.metrics) { metric in
                        Text("\(metric.label): \(Self.formatMetric(metric))")
                            .font(.system(size: 11))
                            .foregroundStyle(SettingsInk.quiet)
                            .monospacedDigit()
                    }
                }
            }

            if let reset = account.nextRetryAfter, reset > now, account.windows.isEmpty {
                Text("Retry after \(reset.formatted(.relative(presentation: .named))) (\(reset.formatted(date: .omitted, time: .shortened)))")
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsInk.quiet)
                    .monospacedDigit()
            }

            if let models = account.routedModels, !models.isEmpty {
                DisclosureGroup(
                    showsModels ? "Hide routed models (\(models.count))" : "Routed models (\(models.count))",
                    isExpanded: $showsModels
                ) {
                    Text(models.joined(separator: ", "))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(SettingsInk.quiet)
                        .textSelection(.enabled)
                        .padding(.top, 4)
                }
                .font(.system(size: 11.5))
            }

            if account.successCount != nil || account.failedCount != nil {
                HStack(spacing: 10) {
                    if let ok = account.successCount {
                        Text("\(ok) ok")
                    }
                    if let fail = account.failedCount, fail > 0 {
                        Text("\(fail) failed")
                    }
                    if let lastGood = account.lastGoodAt, account.isStaleReading {
                        Text("Last updated \(lastGood.formatted(.relative(presentation: .named)))")
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(SettingsInk.quiet)
                .monospacedDigit()
            }
        }
        .settingsBlock()
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var unavailableDetail: some View {
        switch account.availability {
        case .available:
            Text("No active limit windows reported by upstream.")
                .font(.system(size: 11.5))
                .foregroundStyle(SettingsInk.quiet)
        case .unavailable(let reason):
            Text("Limits unavailable: \(reason)")
                .font(.system(size: 11.5))
                .foregroundStyle(SettingsInk.quiet)
        case .authError(let reason):
            Text("Authentication error: \(reason)")
                .font(.system(size: 11.5))
                .foregroundStyle(SettingsInk.word(.red, in: colorScheme, on: theme))
        }
    }

    private func quotaWindowRow(_ window: CLIProxyQuotaWindow) -> some View {
        let matchesModel = highlightedModelID != nil && window.appliesTo(modelID: highlightedModelID)
        let used = window.usedFraction.map { min(max($0, 0), 1) }

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(window.label)
                    .font(.system(size: 11.5, weight: matchesModel ? .semibold : .regular))
                if let unit = window.unit, let remaining = window.remainingCount {
                    Text(Self.formatUnitCount(remaining: remaining, total: window.totalCount, unit: unit))
                        .font(.system(size: 11))
                        .foregroundStyle(SettingsInk.quiet)
                        .monospacedDigit()
                }
                Spacer(minLength: 6)
                if let resetsAt = window.resetsAt, resetsAt > now {
                    Text("resets \(resetsAt.formatted(.relative(presentation: .named)))")
                        .font(.system(size: 11))
                        .foregroundStyle(SettingsInk.quiet)
                        .monospacedDigit()
                        .help(resetsAt.formatted(date: .abbreviated, time: .shortened))
                } else {
                    Text("reset unknown")
                        .font(.system(size: 11))
                        .foregroundStyle(SettingsInk.quiet)
                }
                if let usedFraction = window.usedFraction {
                    Text(usedFraction.formatted(.percent.precision(.fractionLength(0))))
                        .font(.system(size: 11.5, weight: .medium))
                        .monospacedDigit()
                }
            }
            if let used {
                Capsule()
                    .fill(Color.primary.opacity(0.1))
                    .frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule()
                                .fill(ContextRing.color(at: used, in: colorScheme, on: theme))
                                .frame(width: proxy.size.width * used)
                        }
                    }
            }
        }
    }

    private var healthColor: Color? {
        switch account.health.category {
        case .healthy:                .green
        case .rateLimited, .temporarilyUnavailable: .orange
        case .quotaExhausted, .authenticationFailure, .unknownError: .red
        case .disabled:               nil
        }
    }

    private static func formatUnitCount(
        remaining: Double,
        total    : Double?,
        unit     : CLIProxyQuotaWindow.QuotaUnit
    ) -> String {
        let suffix: String = switch unit {
        case .requests: "req"
        case .tokens:   "tok"
        case .credits:  "credits"
        case .currency(let code): code
        }
        let remText = UsageWording.tokens(Int(remaining.rounded()))
        if let total, total > 0 {
            return "\(remText)/\(UsageWording.tokens(Int(total.rounded()))) \(suffix)"
        }
        return "\(remText) \(suffix)"
    }

    private static func formatMetric(_ metric: CLIProxyQuotaMetric) -> String {
        if let currency = metric.currency, currency.count == 3 {
            return metric.value.formatted(.currency(code: currency))
        }
        let number = metric.value.formatted(.number.precision(.fractionLength(0...2)))
        if let unit = metric.unit, !unit.isEmpty {
            return "\(number) \(unit)"
        }
        return number
    }
}
#endif
