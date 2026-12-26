#if os(macOS)
import SwiftUI

/// What the accounts behind CLIProxyAPI have left, in the usage of a chat that goes through it.
struct UsagePoolSection: View {

    let store: CLIProxyStore
    /// The model of the chat. The accounts that serve it are open from the start.
    let model: String

    var body: some View {
        TimelineView(.everyMinute) { context in
            content(at: context.date)
        }
    }

    private func content(at now: Date) -> some View {
        let state    = store.limitsState
        let accounts = state.snapshot?.accounts ?? []
        let groups   = PoolGroup.groups(of: accounts, at: now)
        let issue    = PoolIssue(configuration: store.configuration, state: state)

        return VStack(alignment: .leading, spacing: 0) {
            Divider()

            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Account limits")
                        .usageCaption()
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    ProviderIconButton(
                        title : "Refresh Limits",
                        symbol: "arrow.clockwise",
                        look  : .inset,
                        isBusy: state.isLoading,
                        turns : true
                    ) {
                        Task { await store.refreshLimits(force: true) }
                    }
                    .disabled(!store.configuration.isInUse || !store.configuration.hasUsableManagementKey)
                    // As tall as the caption, and its arrow at the margin.
                    .padding(.vertical, -8)
                    .padding(.trailing, -7)
                }
                if let issue {
                    PoolIssueView(issue: issue)
                } else if groups.isEmpty {
                    Text(state.snapshot == nil ? "Reading the limits…" : "No account is on at this server")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                ForEach(groups) { group in
                    PoolGroupView(group: group, now: now, isCompact: true, isOpen: groups.count == 1 || serves(group, among: accounts))
                }
                if let read = state.snapshot?.fetchedAt, !groups.isEmpty {
                    Text("What each account has left, read \(PoolWording.age(of: read, at: now))")
                        .usageCaption()
                }
            }
            .padding(.vertical, 16)
        }
    }

    /// Only when the server says which models an account serves.
    private func serves(
        _ group       : PoolGroup,
        among accounts: [CLIProxyAccountLimits]
    ) -> Bool {
        let members = Set(group.accounts.map(\.id))
        return accounts.contains { members.contains($0.id) && $0.routedModels != nil && $0.appliesTo(modelID: model) }
    }
}
#endif
