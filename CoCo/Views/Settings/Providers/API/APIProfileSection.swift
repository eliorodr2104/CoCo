#if os(macOS)
import SwiftUI

/// Sets up a server chats can go to: which one, what carries the chats, its address, its key and a test. All of it is
/// in sight, in the order it is done.
struct APIProfileSection: View {

    let stores: [CLIProxyStore]
    /// The one of `kind`.
    let store : CLIProxyStore

    @Binding
    var kind: APIProfileKind

    @State
    private var draft = APIProfileDraft()

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var configuration: CLIProxyConfiguration { store.configuration }

    var body: some View {
        let steps = APIProfileSteps(kind: store.kind, configuration: configuration, state: store.state)

        SettingsSection(
            title: "API Profiles",
            item : .agent(store.kind.provider)
        ) {
            APIProfilePresets(stores: stores, selection: $kind)

            SettingsRow(.proxyServer) {
                HStack(spacing: 12) {
                    // That it is on, the switch says.
                    if store.badge != .on {
                        ProviderBadgeView(badge: store.badge)
                            .transition(.opacity)
                    }
                    Toggle(
                        SettingsItem.proxyServer.title,
                        isOn: Binding(
                            get: { configuration.isEnabled },
                            set: { store.setEnabled($0) }
                        )
                    )
                }
            }
            .padding(.vertical, 4)
            .help("Shows \(store.kind.title) in the model picker. When off, CoCo asks nothing of it.")

            if let earlier = configuration.strandedKeyOrigin {
                mismatch(earlier)
            }

            SettingsRow("Runs through") {
                SettingsSegmented(
                    title    : "Runs through",
                    values   : APIRunner.allCases,
                    label    : \.title,
                    selection: Binding(
                        get: { configuration.usedRunner },
                        set: { store.setRunner($0) }
                    )
                )
            }
            .padding(.vertical, 4)
            .help("Chats run in it on this Mac, and ask \(store.kind.title) for the answers. \(configuration.usedRunner.requirement)")

            APIProfileServerStep(store: store, state: steps.server, draft: $draft)
            APIProfileKeyStep(store: store, state: steps.key, draft: draft)
            APIProfileConnectionStep(store: store, state: steps.connection, draft: draft)
        }
        .disabled(!store.isLoaded)
        .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: store.kind)
        .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: configuration)
        .onChange(of: configuration.baseURLString, initial: true, showAddress)
        .onChange(of: store.kind, showAddress)
    }

    private func mismatch(_ earlier: String) -> some View {
        SettingsNotice(
            title  : "This key was given for another server",
            message: "It belongs to \(earlier). CoCo does not send it anywhere else, and chats wait. Enter it again below, "
                + "or confirm that \(configuration.endpoint?.origin ?? "this server") may have it."
        ) {
            if configuration.endpoint != nil {
                Button("Use for This Server") {
                    Task { await store.moveKeyToCurrentServer() }
                }
                .disabled(draft.isChanged(from: configuration))
            }
            Button("Remove Key", role: .destructive) {
                Task { await store.removeKey() }
            }
        }
        .disabled(store.isChangingKey)
    }

    private func showAddress() {
        draft = APIProfileDraft(of: store.kind, configuration: configuration)
    }
}

#Preview("API Profiles · Dark") {
    @Previewable @State var kind = APIProfileKind.cliProxy
    @Previewable @State var services = AppServices.makePreviewServices()

    SettingsPane {
        if let store = services.apiProfiles.first(where: { $0.kind == kind }) {
            APIProfileSection(stores: services.apiProfiles, store: store, kind: $kind)
        }
    }
    .frame(width: 640, height: 640)
    .preferredColorScheme(.dark)
}
#endif
