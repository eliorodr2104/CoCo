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

    private var configuration: CLIProxyConfiguration { store.configuration }

    var body: some View {
        APIProfileStepRow(number: 2, title: SettingsItem.proxyKey.title, state: state, item: .proxyKey) {
            if configuration.hasUsableKey, !isReplacing {
                Button("Replace…") { isReplacing = true }
                Button("Remove", role: .destructive) {
                    Task { await store.removeKey() }
                }
            } else if isReplacing {
                Button("Cancel", action: endEntry)
            } else if !store.kind.needsKey, configuration.keyOrigin == nil {
                Text("Only if the server asks for one")
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsInk.quiet)
            }
        } content: {
            if configuration.hasUsableKey, !isReplacing {
                Label {
                    Text("In your macOS Keychain, sent only to \(configuration.keyOrigin ?? "")")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10))
                }
                .font(.system(size: 12))
                .foregroundStyle(SettingsInk.quiet)
            } else {
                CoCoAPIKeyField(
                    title               : "API key",
                    key                 : $keyDraft,
                    showsKeychainCaption: true,
                    onSave              : save
                )
                .disabled(!draft.allowsKey(for: configuration))

                if !draft.allowsKey(for: configuration) {
                    Text("Save the base URL first: the key is kept for that server only.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsInk.quiet)
                }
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
