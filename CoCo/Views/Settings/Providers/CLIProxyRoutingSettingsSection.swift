#if os(macOS)
import SwiftUI

/// Configures CLIProxyAPI routing strategy, fixed account selection, live routing status,
/// and the local multi-account credential pool used by Direct API mode.
struct CLIProxyRoutingSettingsSection: View {

    let store: CLIProxyStore

    @State
    private var showsAddAccount = false

    @State
    private var newLabel = ""

    @State
    private var newBaseURL = ""

    @State
    private var newAccountError: String?

    @State
    private var keyEntryAccountID: String?

    @State
    private var accountKeyDraft = ""

    private var configuration: CLIProxyConfiguration { store.configuration }
    private var accounts: [CLIProxyAccount] { configuration.effectiveAccounts }
    private var snapshot: CLIProxyLimitsSnapshot? { store.limitsState.snapshot }

    var body: some View {
        SettingsSection(
            title : SettingsItem.proxyRouting.title,
            footer: "Direct API applies this routing strategy across enabled accounts. When running through Claude Code or Codex, CLIProxyAPI's own server-side strategy controls upstream rotation.",
            item  : .proxyRouting
        ) {
            SettingsRow(
                "Strategy",
                detail: configuration.effectiveRoutingStrategy.detail
            ) {
                Picker(
                    "Strategy",
                    selection: Binding(
                        get: { configuration.effectiveRoutingStrategy },
                        set: { store.setRoutingStrategy($0) }
                    )
                ) {
                    ForEach(CLIProxyRoutingStrategy.allCases) { strategy in
                        Text(strategy.title).tag(strategy)
                    }
                }
                .frame(width: 176)
            }

            if configuration.effectiveRoutingStrategy == .fixed, !accounts.isEmpty {
                SettingsRow("Fixed account", detail: "Requests will not fail over to other accounts.") {
                    Picker(
                        "Fixed account",
                        selection: Binding(
                            get: { configuration.fixedAccountID ?? accounts.first?.id ?? "" },
                            set: { store.setFixedAccountID($0) }
                        )
                    ) {
                        ForEach(accounts) { account in
                            Text(account.label).tag(account.id)
                        }
                    }
                    .frame(width: 176)
                }
            }

            routingStatusRow

            if configuration.usedRunner == .direct {
                ForEach(accounts) { account in
                    accountRow(account)
                }

                if showsAddAccount {
                    addAccountEditor
                } else {
                    SettingsRow("Credential pool", detail: "Add extra CLIProxyAPI endpoints or API keys for failover and rotation.") {
                        Button("Add Account…") {
                            newLabel = ""
                            newBaseURL = configuration.baseURLString
                            newAccountError = nil
                            showsAddAccount = true
                        }
                    }
                }
            }
        }
    }

    private var routingStatusRow: some View {
        let serverText = snapshot?.serverRoutingStrategy.map {
            CLIProxyRoutingStrategy.displayTitle(forServerStrategy: $0)
        }
        let usableText: String = {
            if let summary = snapshot?.summary {
                return "\(summary.usableAccounts) of \(summary.totalAccounts) server accounts usable"
            }
            let enabledCount = accounts.filter(\.isEnabled).count
            return enabledCount == 1 ? "1 local account enabled" : "\(enabledCount) local accounts enabled"
        }()

        return SettingsRow(
            "Routing status",
            detail: serverText.map { "\(usableText) · Server: \($0)" } ?? usableText
        ) {
            StatusPill(
                title: configuration.effectiveRoutingStrategy.title,
                color: .primary
            )
        }
    }

    private func accountRow(_ account: CLIProxyAccount) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(account.label)
                            .font(.system(size: 13, weight: .medium))
                        if account.id == CLIProxyAccount.primaryID {
                            StatusPill(title: "Primary", color: .primary)
                        }
                        if account.strandedKeyOrigin != nil {
                            StatusPill(title: "Key mismatch", color: .orange)
                        } else if account.hasUsableKey {
                            StatusPill(title: "Key saved", color: .green)
                        }
                    }
                    Text(account.baseURLString)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(SettingsInk.quiet)
                }
                Spacer(minLength: 8)

                if account.id != CLIProxyAccount.primaryID {
                    Button(keyEntryAccountID == account.id ? "Cancel Key" : (account.hasUsableKey ? "Replace Key" : "Add Key")) {
                        if keyEntryAccountID == account.id {
                            keyEntryAccountID = nil
                            accountKeyDraft = ""
                        } else {
                            keyEntryAccountID = account.id
                            accountKeyDraft = ""
                        }
                    }
                }
                Toggle(
                    "Enable \(account.label)",
                    isOn: Binding(
                        get: { account.isEnabled },
                        set: { store.setAccountEnabled(account.id, isEnabled: $0) }
                    )
                )
                .labelsHidden()
                if account.id != CLIProxyAccount.primaryID {
                    Button("Remove", role: .destructive) {
                        Task { await store.removeAccount(account.id) }
                    }
                }
            }

            if keyEntryAccountID == account.id {
                CoCoAPIKeyField(
                    title               : "API key for \(account.label)",
                    key                 : $accountKeyDraft,
                    showsKeychainCaption: true,
                    onSave              : {
                        let id = account.id
                        let key = accountKeyDraft
                        Task {
                            if await store.saveAccountKey(key, for: id) {
                                keyEntryAccountID = nil
                                accountKeyDraft = ""
                            }
                        }
                    }
                )
            }
        }
        .settingsBlock()
    }

    private var addAccountEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            CoCoTextField(
                title      : "Account label",
                placeholder: "e.g. Work pool",
                text       : $newLabel
            )
            CoCoTextField(
                title       : "Endpoint URL",
                placeholder : "https://proxy.example.com",
                text        : $newBaseURL,
                isMonospaced: true,
                error       : newAccountError
            )
            HStack(spacing: 8) {
                Button("Add Account") {
                    do {
                        _ = try store.addAccount(label: newLabel, baseURLString: newBaseURL)
                        newAccountError = nil
                        showsAddAccount = false
                    } catch {
                        newAccountError = error.localizedDescription
                    }
                }
                Button("Cancel") {
                    newAccountError = nil
                    showsAddAccount = false
                }
            }
        }
        .settingsBlock()
    }
}
#endif
