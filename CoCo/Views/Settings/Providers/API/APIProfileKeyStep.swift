#if os(macOS)
import SwiftUI

/// The key of the server, which is only ever sent to the one it was given for.
struct APIProfileKeyStep: View {

    let store: CLIProxyStore
    let state: ProviderStep.State
    let draft: APIProfileDraft

    @State
    private var keyDraft = ""

    @State
    private var isReplacing = false

    @State
    private var isAskingToRemove = false

    private var configuration: CLIProxyConfiguration { store.configuration }

    var body: some View {
        APIProfileStepRow(number: 2, title: SettingsItem.proxyKey.title, state: state, item: .proxyKey) {
            HStack(spacing: 8) {
                if configuration.hasUsableKey, !isReplacing {
                    ProviderIconButton(title: "Replace Key…", symbol: "pencil") { isReplacing = true }
                    ProviderIconButton(title: "Remove Key…", symbol: "trash", look: .destructive) { isAskingToRemove = true }
                } else if isReplacing {
                    ProviderIconButton(title: "Keep the Saved Key", symbol: "xmark", action: endEntry)
                } else if !store.kind.needsKey, configuration.keyOrigin == nil {
                    StatusPill(title: "Optional")
                        .help("Only if the server asks for one")
                }
            }
            .confirmationDialog("Remove the key of \(store.kind.title)?", isPresented: $isAskingToRemove) {
                Button("Remove Key", role: .destructive) {
                    Task { await store.removeKey() }
                }
            } message: {
                Text("It is deleted from your macOS Keychain.")
            }
        } content: {
            if configuration.hasUsableKey, !isReplacing {
                Label("In Keychain, only for \(configuration.keyOrigin ?? "")", systemImage: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help("In your macOS Keychain, and sent only to this server")
                    .accessibilityLabel("Key saved in your macOS Keychain, sent only to \(configuration.keyOrigin ?? "")")
            } else if draft.allowsKey(for: configuration) {
                ProviderKeyField(key: $keyDraft, onSave: save)
                    .help("Kept in your macOS Keychain, and sent only to this server")
            } else {
                // A key is kept for one server, so there is nothing to type it for yet.
                Text("Save the base URL first.")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
            }

            if let error = store.keyError {
                ProviderErrorText(message: error)
            }
        }
        .disabled(store.isChangingKey)
        // What was typed for one server is not for the next.
        .onChange(of: store.kind, endEntry)
        .onChange(of: configuration.keyOrigin, endEntry)
        .onChange(of: configuration.baseURLString, endEntry)
    }

    private func save() {
        Task {
            if await store.saveKey(keyDraft) { endEntry() }
        }
    }

    private func endEntry() {
        keyDraft    = ""
        isReplacing = false
    }
}
#endif
