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
    private var drafts = APIProfileDrafts()

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var configuration: CLIProxyConfiguration { store.configuration }

    private var shown: APIProfileDrafts.Shown {
        APIProfileDrafts.Shown(kind: store.kind, configuration: configuration)
    }

    private var steps: APIProfileSteps {
        APIProfileSteps(kind: store.kind, configuration: configuration, state: store.state, limits: store.limitsState)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            profile

            ProviderReveal(isShown: steps.hasAccounts) {
                VStack(alignment: .leading, spacing: SettingsRowMetrics.sectionGap) {
                    CLIProxyRoutingSection(store: store)
                    CLIProxyLimitsSection(store: store)
                }
                .padding(.top, SettingsRowMetrics.sectionGap)
            }
        }
        .disabled(!store.isLoaded)
        .animation(reducesMotion ? nil : .smooth(duration: 0.32), value: shown)
        .onChange(of: shown) { old, new in drafts.settle(from: old, to: new) }
    }

    /// The card is the same one for every server: its rows stay where they are and only what they say changes. What
    /// only some servers have opens and closes inside the row it follows.
    private var profile: some View {
        let kind  = store.kind
        let shown = shown
        let steps = steps
        let draft = drafts[shown]

        return SettingsSection(title: "API Profiles") {
            APIProfilePresets(stores: stores, selection: $kind)
                // A place to land for each. As the name of the whole card it would make it another card each time.
                .overlay {
                    ForEach(stores, id: \.kind) { store in
                        Color.clear
                            .settingsLanding(.agent(store.kind.provider), cornerRadius: CoCoRadii.codeBox)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }

            VStack(alignment: .leading, spacing: 0) {
                use
                ProviderReveal(isShown: steps.earlierServer != nil, isDivided: true) {
                    mismatch(steps.earlierServer ?? "", draft: draft)
                }
                ProviderReveal(isShown: steps.hasRunner, isDivided: true) {
                    APIProfileRunnerRow(store: store)
                        .padding(.vertical, 4)
                }
            }

            APIProfileServerStep(
                store: store,
                state: steps.server,
                draft: Binding(get: { drafts[shown] }, set: { drafts[shown] = $0 })
            )
            APIProfileKeyStep(
                store: store,
                state: steps.key,
                draft: draft,
                entry: Binding(get: { drafts[key: kind] }, set: { drafts[key: kind] = $0 })
            )
            VStack(alignment: .leading, spacing: 0) {
                APIProfileConnectionStep(store: store, state: steps.connection, draft: draft)
                ProviderReveal(isShown: steps.hasManagement, isDivided: true) {
                    CLIProxyManagementKeyStep(store: store, state: steps.management, draft: draft, entry: $drafts.managementKey)
                }
            }
        }
    }

    private var use: some View {
        SettingsRow(.proxyServer) {
            HStack(spacing: 12) {
                // That it is on, the switch says.
                if store.badge != .on {
                    ProviderBadgeView(badge: store.badge)
                        .transition(.providerSwap(reducesMotion: reducesMotion))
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
    }

    private func mismatch(
        _ earlier: String,
        draft    : APIProfileDraft
    ) -> some View {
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
