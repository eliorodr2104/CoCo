#if os(macOS)
import SwiftUI

/// The agents found on this Mac and the servers chats can go to, each with its facts in sight and the way to set it up
/// (`COCO-002`).
struct ProviderSettingsView: View {

    let services: AppServices

    @State
    private var model: ProviderListModel

    @State
    private var openProvider: ModelProvider?

    /// The API profile shown, one at a time.
    @State
    private var shownProfile = APIProfileKind.cliProxy

    @Environment(\.settingsArrival)
    private var arrival

    init(
        services: AppServices,
        model   : ProviderListModel? = nil
    ) {
        self.services = services
        _model = State(
            initialValue: model ?? ProviderListModel(registry: services.acpRegistry, diagnostics: services.diagnostics)
        )
    }

    var body: some View {
        SettingsPane {
            ProviderAgentsSection(
                model       : model,
                onSetUp     : { services.isOnboardingPresented = true },
                openProvider: $openProvider
            )

            if let store = services.apiProfiles.first(where: { $0.kind == shownProfile }) {
                APIProfileSection(stores: services.apiProfiles, store: store, kind: $shownProfile)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ProviderRefreshButton(isBusy: model.list.phase != .ready) {
                    Task { await model.refresh() }
                }
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .task {
            // Until then how the agents are started is not what the person saved.
            await services.restoration?.value
            await model.refresh()
        }
        .onChange(of: arrival, initial: true) {
            guard case .agent(let provider) = arrival?.item else { return }

            if let kind = APIProfileKind(provider: provider) {
                shownProfile = kind
            } else {
                openProvider = provider
            }
        }
    }
}

#Preview("Provider Settings · Dark") {
    ProviderSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 720)
        .preferredColorScheme(.dark)
}

#Preview("Provider Settings · Light") {
    ProviderSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 720)
        .preferredColorScheme(.light)
}
#endif
