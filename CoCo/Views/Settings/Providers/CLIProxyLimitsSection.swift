#if os(macOS)
import SwiftUI

/// Displays CLIProxyAPI account quotas, pooled capacity summary, freshness/staleness state,
/// and authentication/unavailable errors directly from the management API.
struct CLIProxyLimitsSection: View {

    let state         : CLIProxyLimitsLoadState
    let hasManagementKey: Bool
    let isEnabled     : Bool
    var onRefresh     : () -> Void
    var now           : Date = .now

    var body: some View {
        SettingsSection(
            title : SettingsItem.proxyLimits.title,
            footer: "Limits are read directly from CLIProxyAPI's management API every 5 minutes and after relevant requests or quota errors. Unknown values are shown as unavailable, never estimated.",
            item  : .proxyLimits
        ) {
            if hasManagementKey, isEnabled {
                Button("Refresh Limits", action: onRefresh)
                    .disabled(state.isLoading)
            }
        } content: {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        if !isEnabled {
            Text("Enable CLIProxyAPI to inspect account limits.")
                .font(.system(size: 13))
                .foregroundStyle(SettingsInk.quiet)
                .settingsBlock()
        } else if !hasManagementKey {
            Text("Add a management key above to retrieve live account limits, quotas, and reset times from CLIProxyAPI.")
                .font(.system(size: 13))
                .foregroundStyle(SettingsInk.quiet)
                .settingsBlock()
        } else {
            switch state {
            case .idle:
                Text("No limits loaded yet. Select Refresh Limits to query CLIProxyAPI.")
                    .font(.system(size: 13))
                    .foregroundStyle(SettingsInk.quiet)
                    .settingsBlock()

            case .loading(let previous):
                SettingsProgress(text: "Loading account limits…")
                    .settingsBlock()
                if let previous {
                    snapshotViews(previous, forceStaleLabel: true)
                }

            case .failed(let message, let isAuthError, let previous):
                SettingsNotice(
                    title  : isAuthError ? "Management authentication failed" : "Limits unavailable",
                    message: message,
                    symbol : isAuthError ? "lock.slash.fill" : "exclamationmark.triangle.fill",
                    color  : isAuthError ? .red : .orange
                ) {
                    Button("Retry", action: onRefresh)
                }
                if let previous {
                    snapshotViews(previous, forceStaleLabel: true)
                }

            case .loaded(let snapshot):
                snapshotViews(snapshot, forceStaleLabel: false)
            }
        }
    }

    @ViewBuilder
    private func snapshotViews(
        _ snapshot     : CLIProxyLimitsSnapshot,
        forceStaleLabel: Bool
    ) -> some View {
        let freshness = snapshot.freshness(at: now)
        let isStale: Bool = {
            if forceStaleLabel { return true }
            if case .stale = freshness { return true }
            return false
        }()

        freshnessBanner(snapshot, freshness: freshness, isStale: isStale)

        if snapshot.accounts.isEmpty {
            Text("No accounts reported by CLIProxyAPI.")
                .font(.system(size: 13))
                .foregroundStyle(SettingsInk.quiet)
                .settingsBlock()
        } else {
            let pooledGroups = CLIProxyPooledLimits.build(from: snapshot.accounts, at: now)
            if !pooledGroups.isEmpty {
                CLIProxyPooledLimitsView(groups: pooledGroups, now: now)
            }
            CLIProxyLimitsSummaryCard(summary: snapshot.summary, now: now)
            ForEach(snapshot.accounts) { account in
                CLIProxyAccountLimitsRow(account: account, now: now)
            }
        }
    }

    @ViewBuilder
    private func freshnessBanner(
        _ snapshot: CLIProxyLimitsSnapshot,
        freshness : CLIProxyLimitsSnapshot.Freshness,
        isStale   : Bool
    ) -> some View {
        let versionText = snapshot.managementVersion.map { "API \($0.rawValue)" } ?? "API unknown"
        let updated = snapshot.fetchedAt.formatted(.relative(presentation: .named))

        HStack(spacing: 8) {
            if isStale {
                StatusPill(title: "Stale data", color: .orange)
            } else if case .unavailable = freshness {
                StatusPill(title: "Unavailable", color: .red)
            } else {
                StatusPill(title: "Current", color: .green)
            }
            Text("Updated \(updated) · \(versionText)")
                .font(.system(size: 11.5))
                .foregroundStyle(SettingsInk.quiet)
                .monospacedDigit()
            Spacer(minLength: 8)
            if case .stale(_, let reason) = freshness, let reason {
                Text(reason)
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsInk.quiet)
                    .lineLimit(1)
            }
        }
        .settingsBlock()
    }
}
#endif
