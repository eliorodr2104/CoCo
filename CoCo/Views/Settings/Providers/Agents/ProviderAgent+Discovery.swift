#if os(macOS)
nonisolated extension ProviderAgent {

    private static let shownEvents = 3

    /// Looks for the agents on this Mac except `skipped`, off the main actor. Files are looked at and nothing is started.
    @concurrent
    static func discover(
        through registry: ProviderRegistry,
        diagnostics     : ProviderDiagnosticsStore,
        except skipped  : Set<ModelProvider> = []
    ) async -> [ModelProvider: ProviderAgent] {
        let profiles    = await registry.allProfiles().filter { !skipped.contains($0.key) }
        let connections = await registry.states()
        let events      = await diagnostics.snapshot()

        var agents: [ModelProvider: ProviderAgent] = [:]
        for result in await ProviderDiscoveryService.discover(profiles: profiles) where !skipped.contains(result.provider) {
            let provider    = result.provider
            let adapterPath = ACPAdapterRecommendation.recommendation(for: provider)
                .flatMap(ACPAdapterInstaller.resolvedAdapterPath)
            agents[provider] = ProviderAgent(
                result        : result,
                version       : result.resolvedPath.flatMap(ProviderVersion.installed),
                profile       : profiles[provider],
                adapterPath   : adapterPath,
                adapterVersion: adapterPath.flatMap(ProviderVersion.installed),
                connection    : connections[provider],
                events        : Array(events.reversed().lazy.filter { $0.provider == provider }.prefix(shownEvents))
            )
        }
        return agents
    }
}
#endif
