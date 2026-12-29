#if os(macOS)
import SwiftUI

/// The key of the server, which is only ever sent to the one it was given for.
struct APIProfileKeyStep: View {

    let store: CLIProxyStore
    let state: ProviderStep.State
    let draft: APIProfileDraft

    /// Of this server, and kept for as long as the pane is open.
    @Binding
    var entry: APIProfileKeyEntry

    @State
    private var isAskingToRemove = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var configuration: CLIProxyConfiguration { store.configuration }

    var body: some View {
        let swap = AnyTransition.providerSwap(reducesMotion: reducesMotion)

        APIProfileStepRow(number: 2, title: SettingsItem.proxyKey.title, state: state, item: .proxyKey) {
            HStack(spacing: 8) {
                if configuration.hasUsableKey, !entry.isReplacing {
                    HStack(spacing: 8) {
                        ProviderIconButton(title: "Replace Key…", symbol: "pencil") { entry.isReplacing = true }
                        ProviderIconButton(title: "Remove Key…", symbol: "trash", look: .destructive) { isAskingToRemove = true }
                    }
                    .transition(swap)
                } else if entry.isReplacing {
                    ProviderIconButton(title: "Keep the Saved Key", symbol: "xmark", action: endEntry)
                        .transition(swap)
                } else if !store.kind.needsKey, configuration.keyOrigin == nil {
                    StatusPill(title: "Optional")
                        .help("Only if the server asks for one")
                        .transition(swap)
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
            if configuration.hasUsableKey, !entry.isReplacing {
                APIProfileKeyPlace(origin: configuration.keyOrigin ?? "")
                    .transition(swap)
            } else if draft.allowsKey(for: configuration) {
                ProviderKeyField(key: $entry.text, showsTitle: false, owner: store.kind, onSave: save)
                    .help("Kept in your macOS Keychain, and sent only to this server")
                    .transition(swap)
            } else {
                // A key is kept for one server, so there is nothing to type it for yet.
                Text("Save the base URL first.")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
                    .transition(swap)
            }

            if let error = store.keyError {
                ProviderErrorText(message: error)
                    .transition(swap)
            }
        }
        .disabled(store.isChangingKey)
    }

    private func save() {
        Task {
            if await store.saveKey(entry.text) { endEntry() }
        }
    }

    private func endEntry() {
        entry = APIProfileKeyEntry()
    }
}
#endif
