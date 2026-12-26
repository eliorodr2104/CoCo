#if os(macOS)
nonisolated extension ProviderAgent {

    private static let shownEvents = 3

    /// Looks for every agent on this Mac, off the main actor. Files are looked at and nothing is started.
    @concurrent
    static func discover(
        through registry: ProviderRegistry,
        diagnostics     : ProviderDiagnosticsStore
    ) async -> [ModelProvider: ProviderAgent] {
        let profiles    = await registry.allProfiles()
        let connections = await registry.states()
        let events      = await diagnostics.snapshot()

        var agents: [ModelProvider: ProviderAgent] = [:]
        for result in await ProviderDiscoveryService.discover(profiles: profiles) {
            let provider = result.provider
            agents[provider] = ProviderAgent(
                result     : result,
                version    : result.resolvedPath.flatMap(ProviderVersion.installed),
                profile    : profiles[provider],
                adapterPath: ACPAdapterRecommendation.recommendation(for: provider)
                    .flatMap(ACPAdapterInstaller.resolvedAdapterPath),
                connection : connections[provider],
                events     : Array(events.reversed().lazy.filter { $0.provider == provider }.prefix(shownEvents))
            )
        }
        return agents
    }
}
#endif
