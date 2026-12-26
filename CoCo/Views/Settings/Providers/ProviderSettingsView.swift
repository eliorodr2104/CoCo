#if os(macOS)
import SwiftUI

/// Discovers local ACP/CLI executables and lets users inspect, override, or reset persisted
/// launch profiles (`COCO-002`). One provider is open at a time, under its own line.
struct ProviderSettingsView: View {

    let services: AppServices

    @State
    private var results: [ProviderDiscoveryResult] = []

    @State
    private var profiles: [ModelProvider: ProviderProfile] = [:]

    /// Of the agents that were started since CoCo was opened.
    @State
    private var connections: [ModelProvider: ProviderConnectionState] = [:]

    @State
    private var openProvider: ModelProvider?

    /// The API profile shown, one at a time.
    @State
    private var shownProfile = APIProfileKind.cliProxy

    @State
    private var isRefreshing = false

    @State
    private var installedACPAdapterPaths: [ModelProvider: String] = [:]

    @Environment(\.settingsArrival)
    private var arrival

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        SettingsPane {
            SettingsSection(
                title : "Agents",
                footer: "Found by looking on this Mac. Sign-in is checked when a chat starts."
            ) {
                if isRefreshing {
                    SettingsProgress(text: "Checking…")
                }
                Button("Scan Again") {
                    Task { await refresh() }
                }
                .disabled(isRefreshing)
                .help("Re-scan local agent executables.")
            } content: {
                // The others are servers, and have their own section.
                ForEach(results.filter { APIProfileKind(provider: $0.provider) == nil }) { result in
                    let availability = ProviderAvailability(result: result, connection: connections[result.provider])
                    let guide = ProviderGuide(
                        result            : result,
                        availability      : availability,
                        hasAdapter        : ACPAdapterRecommendation.recommendation(for: result.provider) != nil,
                        isAdapterInstalled: installedACPAdapterPaths[result.provider] != nil
                    )

                    VStack(spacing: 0) {
                        ProviderSettingsRow(
                            result      : result,
                            state       : guide.state,
                            availability: availability,
                            isOpen      : openProvider == result.provider,
                            isEnabled   : services.isProviderEnabled(result.provider),
                            onToggleEnabled: { services.setProvider(result.provider, enabled: $0) }
                        ) {
                            openProvider = openProvider == result.provider ? nil : result.provider
                        }
                        if openProvider == result.provider {
                            ProviderSettingsDetail(
                                services    : services,
                                result      : result,
                                availability: availability,
                                guide       : guide,
                                profile     : profiles[result.provider],
                                adapterPath : installedACPAdapterPaths[result.provider],
                                isScanning  : isRefreshing,
                                onChange    : refresh
                            )
                            .transition(.opacity)
                        }
                    }
                    .clipped()
                    .settingsLanding(.agent(result.provider), cornerRadius: CoCoRadii.control)
                }
            }
            .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: openProvider)

            if let store = services.apiProfiles.first(where: { $0.kind == shownProfile }) {
                CLIProxySettingsForm(store: store, kind: $shownProfile, services: services)
            }
        }
        .task {
            await refresh()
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

    private func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }

        let current = await services.acpRegistry.allProfiles()
        profiles    = current
        connections = await services.acpRegistry.states()
        results     = await ProviderDiscoveryService.discover(profiles: current)
        var adapters: [ModelProvider: String] = [:]
        for (provider, recommendation) in ACPAdapterRecommendation.all {
            if let path = ACPAdapterInstaller.resolvedAdapterPath(for: recommendation) {
                adapters[provider] = path
            }
        }
        installedACPAdapterPaths = adapters
    }
}

#Preview("Provider Settings · Dark") {
    ProviderSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 720)
        .preferredColorScheme(.dark)
}
#endif
