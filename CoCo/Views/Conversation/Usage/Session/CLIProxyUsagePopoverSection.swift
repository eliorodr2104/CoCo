#if os(macOS)
import SwiftUI

/// Compact CLIProxyAPI limits, routing status, and per-account quota display inside `UsagePopover`.
struct CLIProxyUsagePopoverSection: View {

    let state           : CLIProxyLimitsLoadState
    let routingStrategy : CLIProxyRoutingStrategy?
    let hasManagementKey: Bool
    let modelID         : String
    var filterProvider  : ModelProvider? = nil
    var onRefresh       : (() -> Void)?
    var now             : Date = .now

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(filterProvider == nil ? "CLIProxyAPI Limits" : "Shared Quota (CLIProxyAPI)")
                    .usageCaption()
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 6)
                if let onRefresh, hasManagementKey {
                    Button("Refresh", action: onRefresh)
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .disabled(state.isLoading)
                }
            }

            if let routingStrategy {
                HStack {
                    Text("Routing: \(routingStrategy.title)")
                        .usageCaption()
                    if let server = state.snapshot?.serverRoutingStrategy {
                        Spacer(minLength: 6)
                        Text(CLIProxyRoutingStrategy.displayTitle(forServerStrategy: server))
                            .usageCaption()
                    }
                }
            }

            if !hasManagementKey {
                Text("Add a management key in Provider Settings to inspect per-account limits.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            } else {
                loadContent
            }
        }
    }

    @ViewBuilder
    private var loadContent: some View {
        switch state {
        case .idle:
            Text("Limits not loaded yet.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

        case .loading(let previous):
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text("Refreshing limits…")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            if let previous {
                snapshotSummary(previous, forceStale: true)
            }

        case .failed(let message, let isAuthError, let previous):
            Text(isAuthError ? "Auth error: \(message)" : "Unavailable: \(message)")
                .font(.system(size: 11.5))
                .foregroundStyle(isAuthError ? Color.red.legible(in: colorScheme, on: theme) : .secondary)
            if let previous {
                snapshotSummary(previous, forceStale: true)
            }

        case .loaded(let snapshot):
            snapshotSummary(snapshot, forceStale: false)
        }
    }

    @ViewBuilder
    private func snapshotSummary(
        _ snapshot: CLIProxyLimitsSnapshot,
        forceStale: Bool
    ) -> some View {
        let freshness = snapshot.freshness(at: now)
        let isStale: Bool = {
            if forceStale { return true }
            if case .stale = freshness { return true }
            return false
        }()

        HStack(spacing: 6) {
            if isStale {
                StatusPill(title: "Stale", color: .orange)
            }
            Text("updated \(Self.age(of: snapshot.fetchedAt, now: now))")
                .usageCaption()
            Spacer(minLength: 4)
            Text("\(snapshot.summary.usableAccounts)/\(snapshot.summary.totalAccounts) usable")
                .usageCaption()
        }

        if snapshot.summary.rateLimitedAccounts > 0
            || snapshot.summary.quotaExhaustedAccounts > 0
            || snapshot.summary.authenticationFailureAccounts > 0 {
            let parts = [
                snapshot.summary.rateLimitedAccounts > 0 ? "\(snapshot.summary.rateLimitedAccounts) rate limited" : nil,
                snapshot.summary.quotaExhaustedAccounts > 0 ? "\(snapshot.summary.quotaExhaustedAccounts) exhausted" : nil,
                snapshot.summary.authenticationFailureAccounts > 0 ? "\(snapshot.summary.authenticationFailureAccounts) auth error" : nil,
            ].compactMap { $0 }.joined(separator: " · ")
            Text(parts)
                .font(.system(size: 11))
                .foregroundStyle(Color.orange.legible(in: colorScheme, on: theme))
                .monospacedDigit()
        }

        let filtered = snapshot.accounts.filter { $0.appliesTo(modelID: modelID.isEmpty ? nil : modelID) }
        let displayed = filtered.isEmpty ? snapshot.accounts : filtered
        let rawGroups = CLIProxyPooledLimits.build(from: displayed, at: now)
        let pooledGroups = filterProvider.map { target in
            rawGroups.filter { $0.modelProvider == target }
        } ?? rawGroups

        if !pooledGroups.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(pooledGroups) { group in
                    VStack(alignment: .leading, spacing: 7) {
                        if pooledGroups.count > 1 {
                            Text(group.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(group.windows) { window in
                            compactPooledWindow(window)
                        }
                    }
                }
            }
        } else {
            if let capacity = snapshot.summary.availableCapacityFraction {
                let clamped = min(max(capacity, 0), 1)
                let used = 1 - clamped
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Available capacity")
                            .font(.system(size: 11.5))
                        Spacer()
                        Text(clamped.formatted(.percent.precision(.fractionLength(0))))
                            .font(.system(size: 11.5, weight: .medium))
                            .monospacedDigit()
                    }
                    Capsule()
                        .fill(.primary.opacity(0.1))
                        .frame(height: 4)
                        .overlay(alignment: .leading) {
                            GeometryReader { proxy in
                                Capsule()
                                    .fill(ContextRing.color(at: used, in: colorScheme, on: theme))
                                    .frame(width: proxy.size.width * clamped)
                            }
                        }
                }
            }
            ForEach(displayed.prefix(4)) { account in
                compactAccountRow(account)
            }
            if displayed.count > 4 {
                Text("+\(displayed.count - 4) more in Provider Settings")
                    .usageCaption()
            }
        }
    }

    private func compactPooledWindow(_ window: CLIProxyPooledLimits.WindowPool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(window.title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Text(window.remainingFraction.formatted(.percent.precision(.fractionLength(0))))
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                Text("left")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if let delta = window.nextRecoveryDeltaFraction,
                   let resetAt = window.nextRecoveryAt,
                   resetAt > now {
                    let pct = delta.formatted(.percent.precision(.fractionLength(0)))
                    let wait = CLIProxyPooledLimits.compactCountdown(until: resetAt, from: now)
                    Text("+\(pct) in \(wait)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(window.slots) { slot in
                        CLIProxyPooledAccountTile(slot: slot, compact: true, now: now)
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func compactAccountRow(_ account: CLIProxyAccountLimits) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor(for: account.health.category))
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(account.displayName)
                .font(.system(size: 11.5))
                .lineLimit(1)
            Spacer(minLength: 6)
            if let remaining = account.primaryRemainingFraction {
                Text("\(remaining.formatted(.percent.precision(.fractionLength(0)))) left")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } else {
                Text(account.health.title)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            if let reset = account.earliestResetAt, reset > now {
                Text(reset.formatted(.relative(presentation: .named)))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func dotColor(for category: CLIProxyAccountHealth.Category) -> Color {
        switch category {
        case .healthy:                                      Color.green.legible(in: colorScheme, on: theme)
        case .rateLimited, .temporarilyUnavailable:         Color.orange.legible(in: colorScheme, on: theme)
        case .quotaExhausted, .authenticationFailure, .unknownError:
                                                            Color.red.legible(in: colorScheme, on: theme)
        case .disabled:                                     .secondary.opacity(0.5)
        }
    }

    private static func age(of date: Date, now: Date) -> String {
        now.timeIntervalSince(date) < 60 ? "just now" : date.formatted(.relative(presentation: .named))
    }
}
#endif
