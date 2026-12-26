#if os(macOS)
import SwiftUI

/// Origin-pinned management key entry for retrieving CLIProxyAPI account limits and routing state.
struct CLIProxyManagementKeySection: View {

    let store: CLIProxyStore
    let isAddressChanged: Bool

    @State
    private var managementKeyDraft = ""

    @State
    private var isReplacing = false

    private var configuration: CLIProxyConfiguration { store.configuration }

    var body: some View {
        SettingsSection(
            title : SettingsItem.proxyManagementKey.title,
            footer: "Used only to read account limits, usage windows, and routing state from CLIProxyAPI's management API. Stored separately from chat API keys in the macOS Keychain.",
            item  : .proxyManagementKey
        ) {
            if let earlier = configuration.strandedManagementKeyOrigin {
                SettingsNotice(
                    message: "The saved management key was given for \(earlier). CoCo does not send it to any other server. Enter it again, or confirm that this server may have it."
                ) {
                    if configuration.endpoint != nil {
                        Button("Use for This Server") {
                            Task { await store.moveManagementKeyToCurrentServer() }
                        }
                        .disabled(isAddressChanged)
                    }
                    Button("Remove Key", role: .destructive) {
                        Task { await store.removeManagementKey() }
                    }
                }
            }

            if configuration.hasUsableManagementKey, !isReplacing {
                SettingsRow(
                    "Saved in your macOS Keychain",
                    detail: configuration.managementKeyOrigin.map { "Sent only to \($0) management API" }
                ) {
                    HStack(spacing: 8) {
                        Button("Replace…") { isReplacing = true }
                        Button("Remove", role: .destructive) {
                            Task { await store.removeManagementKey() }
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    CoCoAPIKeyField(
                        title               : "Management key (optional, for account limits)",
                        key                 : $managementKeyDraft,
                        showsKeychainCaption: true,
                        onSave              : saveKey
                    )
                    .disabled(configuration.endpoint == nil || isAddressChanged)

                    if configuration.endpoint == nil || isAddressChanged {
                        Text("Save the base URL first: the management key is bound to that server only.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(SettingsInk.quiet)
                    }
                    if isReplacing {
                        Button("Cancel", action: resetDraft)
                    }
                }
                .settingsBlock()
            }

            if let error = store.managementKeyError {
                SettingsNotice(error: error)
            }
        }
        .disabled(store.isChangingKey)
        .onChange(of: configuration.managementKeyOrigin, resetDraft)
        .onChange(of: configuration.baseURLString, resetDraft)
    }

    private func saveKey() {
        Task {
            if await store.saveManagementKey(managementKeyDraft) {
                resetDraft()
                store.startLimitsPolling()
            }
        }
    }

    private func resetDraft() {
        managementKeyDraft = ""
        isReplacing = false
    }
}
#endif
