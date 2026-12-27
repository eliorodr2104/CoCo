#if os(macOS)
import SwiftUI

/// The management key of CLIProxyAPI, which the limits of its accounts are read with. It is not the key chats use.
struct CLIProxyManagementKeyStep: View {

    let store: CLIProxyStore
    let state: ProviderStep.State
    let draft: APIProfileDraft

    @Binding
    var entry: APIProfileKeyEntry

    @State
    private var isAskingToRemove = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var configuration: CLIProxyConfiguration { store.configuration }

    var body: some View {
        let swap = AnyTransition.providerSwap(reducesMotion: reducesMotion)

        APIProfileStepRow(number: 4, title: SettingsItem.proxyManagementKey.title, state: state, item: .proxyManagementKey) {
            HStack(spacing: 8) {
                if entry.isReplacing {
                    ProviderIconButton(title: "Keep the Saved Key", symbol: "xmark", action: endEntry)
                } else if configuration.managementKeyOrigin != nil {
                    if configuration.strandedManagementKeyOrigin != nil {
                        ProviderIconButton(title: "Use for This Server", symbol: "checkmark", look: .prominent) {
                            Task { await store.moveManagementKeyToCurrentServer() }
                        }
                        .disabled(!draft.allowsKey(for: configuration))
                    }
                    ProviderIconButton(title: "Replace Key…", symbol: "pencil") { entry.isReplacing = true }
                    ProviderIconButton(title: "Remove Key…", symbol: "trash", look: .destructive) { isAskingToRemove = true }
                }
            }
            .confirmationDialog("Remove the management key?", isPresented: $isAskingToRemove) {
                Button("Remove Key", role: .destructive) {
                    Task { await store.removeManagementKey() }
                }
            } message: {
                Text("It is deleted from your macOS Keychain, and account limits are no longer shown.")
            }
        } content: {
            if !entry.isReplacing, let earlier = configuration.strandedManagementKeyOrigin {
                stranded(earlier)
                    .transition(swap)
            } else if !entry.isReplacing, let origin = configuration.managementKeyOrigin {
                APIProfileKeyPlace(origin: origin)
                    .transition(swap)
            } else if draft.allowsKey(for: configuration) {
                ProviderKeyField(
                    key       : $entry.text,
                    title     : "Management key",
                    prompt    : "Paste it to see account limits",
                    showsTitle: false,
                    onSave    : save
                )
                .help("Kept in your macOS Keychain, and sent only to this server")
                .transition(swap)
            } else {
                Text("Save the base URL first.")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
                    .transition(swap)
            }

            if let error = store.managementKeyError {
                ProviderErrorText(message: error)
            }
        }
        .disabled(store.isChangingKey)
    }

    private func stranded(_ earlier: String) -> some View {
        Label("Saved for another server, \(earlier)", systemImage: "key.slash")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(SettingsInk.word(.orange, in: colorScheme, on: theme))
            .lineLimit(1)
            .truncationMode(.middle)
            .help("CoCo does not send it to \(configuration.endpoint?.origin ?? "this server") until you say so")
    }

    private func save() {
        Task {
            if await store.saveManagementKey(entry.text) { endEntry() }
        }
    }

    private func endEntry() {
        entry = APIProfileKeyEntry()
    }
}
#endif
