#if os(macOS)
import SwiftUI

/// The empty-chat home: the agents that can answer, with their real status, and in one line the ones
/// that are not here. No bridge reports usage yet, so it says that once instead of showing numbers.
struct NewChatUsageDashboardView: View {

    private struct Agent: Identifiable {
        let provider    : ModelProvider
        let bridge      : ACPAgentProfile.BridgeKind?
        let availability: ProviderAvailability

        var id: ModelProvider { provider }

        var tier: ProviderTierBadge.Tier {
            switch bridge {
            case .acp:                  .acp
            case .claudeCLI, .codexCLI: .cli
            case nil:                   provider == .ollama ? .local : .apiKey
            }
        }
    }

    private static let rowPadding: CGFloat = 8
    private static let logoSide  : CGFloat = 34

    let services   : AppServices
    let projectName: String?

    @Environment(\.openSettings)
    private var openSettings

    @Environment(\.departureMarks)
    private var departureMarks

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    /// Agents with something to say: ready, or one step away from it.
    @State
    private var agents: [Agent] = []

    /// Agents that are not on this Mac, told in one line.
    @State
    private var absent: [Agent] = []

    @State
    private var isLoaded = false

    private var hasReadyProvider: Bool {
        agents.contains { $0.availability == .ready }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                heading

                if isLoaded {
                    agentList
                        .transition(reducesMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Checking agents")
                        .frame(height: 120)
                }
            }
            .frame(maxWidth: 440)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollIndicators(departureMarks?.isCovering == true ? .hidden : .automatic)
        .scrollBounceBehavior(.basedOnSize)
        .task(id: services.isOnboardingPresented) {
            await load()
        }
    }

    private var heading: some View {
        VStack(spacing: 6) {
            Text(projectName ?? "New Chat")
                .font(.title2.weight(.bold))
                .lineLimit(1)
                .truncationMode(.middle)
                .accessibilityAddTraits(.isHeader)

            Text(projectName == nil
                 ? "Choose a project folder below to start."
                 : "Messages run in this folder. Change it below.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var agentList: some View {
        VStack(spacing: 12) {
            CoCoCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(agents) { agent in
                        if agent.id != agents.first?.id {
                            separator
                        }
                        row(agent)
                    }
                    if !absent.isEmpty {
                        if !agents.isEmpty {
                            separator
                        }
                        absentRow
                    }
                }
            }

            Group {
                if hasReadyProvider {
                    Text("Agents don’t report usage to CoCo yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Button("Open Provider Settings") {
                        services.requestedSettingsTab = .providers
                        openSettings()
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                }
            }
        }
    }

    /// Starts under the names, so the logos stand in a column of their own.
    private var separator: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.07))
            .frame(height: 1)
            .padding(.leading, Self.rowPadding + Self.logoSide + 12)
    }

    private func row(_ agent: Agent) -> some View {
        HStack(spacing: 12) {
            ProviderIcon(provider: agent.provider, size: 18, showsBadge: false)
                .frame(width: Self.logoSide, height: Self.logoSide)
                .background(
                    Color.primary.opacity(0.05),
                    in: CoCoRadii.shape(CoCoRadii.concentric(outer: CoCoRadii.card, padding: Self.rowPadding))
                )

            VStack(alignment: .leading, spacing: 1) {
                Text(agent.provider.title)
                    .font(.system(size: 13, weight: .medium))

                Text(agent.bridge == nil ? "Key saved. No chat bridge yet." : "Connects via \(agent.tier.title)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            StatusPill(title: agent.availability.title, color: agent.availability.color)
                .padding(.trailing, 4)
        }
        .padding(Self.rowPadding)
        .accessibilityElement(children: .combine)
    }

    private var absentRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: Self.logoSide, height: Self.logoSide)

            Text(absent.map(\.provider.title).formatted(.list(type: .and)))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help("Not found on this Mac: \(absent.map(\.provider.title).formatted(.list(type: .and)))")

            Spacer(minLength: 8)

            Button("Set Up…") {
                services.isOnboardingPresented = true
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .padding(.trailing, 4)
        }
        .padding(Self.rowPadding)
    }

    private func load() async {
        let profiles = await services.acpRegistry.allProfiles()
        let results = await ProviderDiscoveryService.discover(profiles: profiles)
        let states = await services.acpRegistry.states()
        // API-key providers have no launch profile; list them only once a key is saved.
        let keyed = await Task.detached {
            Set(ModelProvider.allCases.filter {
                KeychainSecretStore.secret(forRef: OnboardingViewModel.apiKeyRef(for: $0)) != nil
            })
        }.value

        let found = results
            .filter { $0.bridge != nil || keyed.contains($0.provider) }
            .map { result in
                Agent(
                    provider    : result.provider,
                    bridge      : result.bridge,
                    availability: ProviderAvailability(result: result, connection: states[result.provider])
                )
            }
        let isAbsent: (Agent) -> Bool = { [.missing, .notConfigured].contains($0.availability) }
        let present = found.filter { !isAbsent($0) }
        withAnimation(isLoaded || departureMarks?.isCovering == true ? nil : .easeOut(duration: 0.3)) {
            // What can answer now comes first; the rest keep their order.
            agents = present.filter { $0.availability == .ready } + present.filter { $0.availability != .ready }
            absent = found.filter(isAbsent)
            isLoaded = true
        }
    }
}

#Preview("Usage Dashboard · Dark") {
    NewChatUsageDashboardView(services: .makePreviewServices(), projectName: "CoCo")
        .frame(width: 700, height: 520)
        .background(Color(CoCoTheme.tokyoNight.groundColorName))
        .environment(\.cocoTheme, .tokyoNight)
        .preferredColorScheme(.dark)
}

#Preview("Usage Dashboard · Light") {
    NewChatUsageDashboardView(services: .makePreviewServices(), projectName: nil)
        .frame(width: 700, height: 520)
        .background(Color(CoCoTheme.graphite.groundColorName))
        .preferredColorScheme(.light)
}
#endif
