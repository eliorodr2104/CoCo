#if os(macOS)
import SwiftUI

/// How chats get to the server: in a command line tool on this Mac, or straight to it, and then through which accounts.
struct CLIProxyRoutingSection: View {

    let store: CLIProxyStore

    @State
    private var edit: CLIProxyAccountEdit?

    @State
    private var leaving: CLIProxyAccount?

    private var configuration: CLIProxyConfiguration { store.configuration }

    var body: some View {
        SettingsSection(title: "Routing", footer: Self.footer(for: configuration)) {
            // One row of the card, for its other parts to open and close with their line.
            VStack(alignment: .leading, spacing: 0) {
                SettingsRow("Direct mode") {
                    Toggle("Direct mode", isOn: Binding(get: { configuration.isDirect }, set: { store.setConnectsDirectly($0) }))
                }
                ProviderReveal(isShown: configuration.isDirect, isDivided: true) {
                    accounts
                        .padding(12)
                }
                ProviderReveal(isShown: configuration.canChooseRouting, isDivided: true) {
                    strategy
                }
                ProviderReveal(isShown: configuration.canChooseRouting && configuration.effectiveRoutingStrategy == .fixed, isDivided: true) {
                    fixedAccount
                }
                ProviderReveal(isShown: !configuration.isDirect, isDivided: true) {
                    APIProfileRunnerRow(store: store)
                }
            }
        }
        .sheet(item: $edit) { CLIProxyAccountSheet(store: store, account: $0.account) }
        .confirmationDialog(
            "Remove \(leaving?.label ?? "")?",
            isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }),
            presenting : leaving
        ) { account in
            Button("Remove Account", role: .destructive) {
                Task { await store.removeAccount(account.id) }
            }
        } message: { _ in
            Text("Its key is deleted from your macOS Keychain.")
        }
    }

    private var accounts: some View {
        let all  = configuration.effectiveAccounts
        let isOn = all.count(where: \.isEnabled)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Accounts")
                    .font(.system(size: 13, weight: .medium))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                ProviderIconButton(title: "Add Account…", symbol: "plus") { edit = CLIProxyAccountEdit(account: nil) }
            }
            VStack(spacing: 0) {
                ForEach(all) { account in
                    CLIProxyAccountRow(
                        account  : account,
                        canTurn  : !account.isEnabled || isOn > 1,
                        onToggle : { store.setAccountEnabled(account.id, isEnabled: $0) },
                        onEdit   : { edit = CLIProxyAccountEdit(account: account) },
                        onRemove : { leaving = account }
                    )
                }
            }
            // While the sheet is open it says so itself.
            if edit == nil, let error = store.accountError {
                ProviderErrorText(message: error)
            }
        }
        .disabled(store.isChangingKey)
        .providerPanel()
    }

    private var strategy: some View {
        SettingsRow("Share chats by") {
            Picker(
                "Share chats by",
                selection: Binding(get: { configuration.effectiveRoutingStrategy }, set: { store.setRoutingStrategy($0) })
            ) {
                ForEach(CLIProxyRoutingStrategy.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            .fixedSize()
        }
        .help(configuration.effectiveRoutingStrategy.detail)
    }

    private var fixedAccount: some View {
        let enabled = configuration.effectiveAccounts.filter(\.isEnabled)

        return SettingsRow("Always use") {
            Picker(
                "Always use",
                // Without a choice it is the first, as it is for the chats.
                selection: Binding(
                    get: { configuration.fixedAccountID ?? enabled.first?.id ?? "" },
                    set: { store.setFixedAccountID($0) }
                )
            ) {
                ForEach(enabled) { Text($0.label).tag($0.id) }
            }
            .pickerStyle(.menu)
            .fixedSize()
        }
    }

    nonisolated static func footer(for configuration: CLIProxyConfiguration) -> String {
        configuration.isDirect
            ? "Chats go straight to the server: text only, without tools or files."
            : "Chats run in \(configuration.usedRunner.title) on this Mac, with its tools and your files."
    }
}
#endif
