#if os(macOS)
import SwiftUI

/// What the accounts behind the server have left, by provider. It asks for as long as it is on screen.
struct CLIProxyLimitsSection: View {

    let store: CLIProxyStore

    var body: some View {
        // The times left are told by the minute.
        TimelineView(.everyMinute) { context in
            section(at: context.date)
        }
        .task(id: store.allowsUnaskedLimits) { store.startLimitsPolling() }
        .onDisappear { store.stopLimitsPolling() }
    }

    private func section(at now: Date) -> some View {
        let state    = store.limitsState
        let snapshot = state.snapshot
        let groups   = PoolGroup.groups(of: snapshot?.accounts ?? [], at: now)
        let issue    = PoolIssue(configuration: store.configuration, state: state)

        return SettingsSection(title: "Account Limits", footer: Self.footer(for: snapshot, at: now)) {
            HStack(spacing: 10) {
                SettingsStatusDot(color: issue.map(\.color) ?? (snapshot == nil ? nil : .green))
                ProviderIconButton(title: "Refresh Limits", symbol: "arrow.clockwise", isBusy: state.isLoading, turns: true) {
                    Task { await store.refreshLimits(force: true) }
                }
                .disabled(!store.configuration.isInUse || !store.configuration.hasUsableManagementKey)
            }
            // As tall as the name beside it, for the cards to stay evenly apart.
            .padding(.vertical, -5)
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                if let issue {
                    PoolIssueView(issue: issue)
                        .providerPanel(tint: issue.color)
                } else if groups.isEmpty {
                    placeholder(isLoading: snapshot == nil)
                        .providerPanel()
                }
                ForEach(groups) { group in
                    PoolGroupView(group: group, now: now, isOpen: true)
                        .providerPanel()
                }
            }
            .padding(12)
        }
        .onChange(of: issue) { _, issue in
            if let issue { AccessibilityNotification.Announcement([issue.title, issue.fix].compactMap(\.self).joined(separator: ". ")).post() }
        }
    }

    @ViewBuilder
    private func placeholder(isLoading: Bool) -> some View {
        if isLoading {
            VStack(alignment: .leading, spacing: 14) {
                ProviderShimmer(width: 90, height: 12)
                ProviderShimmer(width: .infinity, height: NeonBar.height)
            }
            .accessibilityElement()
            .accessibilityLabel("Reading the limits")
        } else {
            Text("No account is on at this server.")
                .font(.system(size: 12.5))
                .foregroundStyle(SettingsInk.quiet)
        }
    }

    /// How to read the bars, and how old they are.
    nonisolated static func footer(
        for snapshot: CLIProxyLimitsSnapshot?,
        at now      : Date
    ) -> String {
        guard let snapshot, !snapshot.accounts.isEmpty else { return "What each account behind this server has left." }

        let age = PoolWording.age(of: snapshot.fetchedAt, at: now)
        return snapshot.freshness(at: now) == .current
            ? "What each account has left, and when it starts again. Read \(age)."
            : "Not everything could be read again. These are the last known figures, from \(age)."
    }
}
#endif
