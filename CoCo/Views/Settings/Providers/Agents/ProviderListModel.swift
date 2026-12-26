#if os(macOS)
import Foundation
import Observation

/// The agents of this Mac as the pane shows them, and all that can be done with one from there.
@Observable
@MainActor
final class ProviderListModel {

    /// The first facts wait this long. Read sooner, they would land in the middle of the pane's own arrival.
    nonisolated static let settling = Duration.milliseconds(400)

    private(set) var list: ProviderListState
    private(set) var tests   : [ModelProvider: ProviderTest] = [:]
    /// When each test ended.
    private(set) var testedAt: [ModelProvider: Date] = [:]
    /// What went wrong with the last thing asked for one.
    private(set) var problems: [ModelProvider: String] = [:]

    /// How far the adapters being connected are. Once one is `.tested`, `tests` has the word on it.
    private var setups   : [ModelProvider: ACPSetupPhase] = [:]
    /// The newest version npm has of the adapters in use, as far as it said.
    private var published: [ModelProvider: ACPAdapterVersion] = [:]

    @ObservationIgnored
    private let registry: ProviderRegistry

    @ObservationIgnored
    private let diagnostics: ProviderDiagnosticsStore

    @ObservationIgnored
    private let settling: Duration

    @ObservationIgnored
    private let updates: ACPAdapterUpdateChecker

    @ObservationIgnored
    private let install: ACPAdapterInstaller.Install

    /// Looks for newer adapters behind what is already shown.
    @ObservationIgnored
    private(set) var updateCheck: Task<Void, Never>?

    /// The test each agent waits for. One that began before its settings changed says nothing about it now.
    @ObservationIgnored
    private var runs: [ModelProvider: UUID] = [:]

    // What the pane last showed, for it to start from there when it is opened again.
    private static weak var shownRegistry: ProviderRegistry?
    private static var shown = ProviderListState()

    init(
        registry   : ProviderRegistry,
        diagnostics: ProviderDiagnosticsStore,
        settling   : Duration = ProviderListModel.settling,
        updates    : ACPAdapterUpdateChecker = .shared,
        install    : @escaping ACPAdapterInstaller.Install = { adapter, version throws(ACPAdapterInstaller.InstallError) in
            try await ACPAdapterInstaller.install(adapter, version: version)
        }
    ) {
        self.registry    = registry
        self.diagnostics = diagnostics
        self.settling    = settling
        self.updates     = updates
        self.install     = install
        list = Self.shownRegistry === registry ? Self.shown : ProviderListState()
    }

    /// Nil until the agent was looked for.
    func badge(of provider: ModelProvider) -> ProviderBadge? {
        list.agents[provider].map { ProviderBadge(availability: $0.availability, test: tests[provider], isLive: $0.isLive) }
    }

    func refresh() async {
        let isFirst = list.phase == .loading
        let reading = list.begin()
        let started = ContinuousClock.now
        let agents  = await ProviderAgent.discover(through: registry, diagnostics: diagnostics)
        if isFirst {
            try? await Task.sleep(until: started + settling)
        }
        list.finish(reading, with: agents)
        if list.phase == .ready {
            Self.shownRegistry = registry
            Self.shown         = list
            // What is shown does not wait for npm.
            updateCheck = Task { [agents = list.agents] in await checkForUpdates(of: agents) }
        }
    }

    // MARK: - Test

    /// Starts the agent and asks whether somebody is signed in.
    func test(_ provider: ModelProvider) async {
        guard tests[provider] != .checking else { return }

        let run = UUID()
        runs[provider]     = run
        tests[provider]    = .checking
        problems[provider] = nil
        let result = await ProviderTest.run(provider, through: registry, as: run)
        guard runs[provider] == run else { return }

        tests[provider]    = result
        testedAt[provider] = .now
        await refresh()
    }

    // MARK: - How it is started

    /// False when it could not be, and `problems` tells why.
    @discardableResult
    func save(_ profile: ProviderProfile) async -> Bool {
        await change(profile.provider) { registry throws(ProviderError) in try await registry.setProfile(profile) }
    }

    func reset(_ provider: ModelProvider) async {
        await change(provider) { registry throws(ProviderError) in await registry.resetProfile(for: provider) }
    }

    /// Starts the agent through the adapter that is there, and tells right away whether it answers.
    func useAdapter(of provider: ModelProvider) async {
        guard let adapter = ACPAdapterRecommendation.recommendation(for: provider),
              await save(adapter.makeACPProfile()) else { return }

        await test(provider)
    }

    // MARK: - ACP adapter

    /// How far connecting `provider` through its adapter is.
    func setup(of provider: ModelProvider) -> ACPSetupPhase {
        switch setups[provider] {
        case .tested?:   tests[provider].map(ACPSetupPhase.tested) ?? .ready
        case let phase?: phase
        case nil:        .ready
        }
    }

    /// What to ask the person before npm is run. What came of an earlier time is forgotten.
    func planInstall(of agent: ProviderAgent) -> ACPAdapterPlan? {
        guard let adapter = agent.adapter, !setup(of: agent.provider).isInstalling else { return nil }

        setups[agent.provider] = nil
        return ACPAdapterPlan(adapter: adapter, installed: agent.adapterVersion, update: update(for: agent))
    }

    /// The newer version of the adapter `agent` is started through. Nil unless npm has one for certain, and where
    /// installing it would undo what the person changed: it puts its own way of starting the agent back.
    func update(for agent: ProviderAgent) -> ACPAdapterVersion? {
        guard let installed = Self.updatablePackage(of: agent)?.installed,
              let latest    = published[agent.provider], installed < latest else { return nil }

        return latest
    }

    /// Runs npm: only once the person has seen the command and agreed to it. Then the agent is started through the
    /// adapter, and tested.
    func installAdapter(
        of provider: ModelProvider,
        version    : ACPAdapterVersion? = nil
    ) async {
        guard let adapter = ACPAdapterRecommendation.recommendation(for: provider), !setup(of: provider).isInstalling else { return }

        setups[provider]   = .installing
        problems[provider] = nil
        let before = await registry.profile(for: provider)
        do {
            _ = try await install(adapter, version)
        } catch {
            setups[provider]   = .failed(message: error.localizedDescription, fix: error.fixCommand)
            problems[provider] = error.localizedDescription
            return
        }
        // Changed by the person meanwhile, it stays the way they want it.
        guard await registry.profile(for: provider) == before else {
            setups[provider] = nil
            await refresh()
            return
        }
        setups[provider] = .switching
        guard await save(adapter.makeACPProfile()) else {
            setups[provider] = .failed(message: problems[provider] ?? "")
            return
        }
        setups[provider] = .tested(.checking)
        await test(provider)
    }

    /// Asks npm about the adapters in use, and about no others.
    func checkForUpdates(of agents: [ModelProvider: ProviderAgent]) async {
        for (provider, package) in agents.compactMapValues(Self.updatablePackage) {
            guard let latest = await updates.latestVersion(of: package.name), published[provider] != latest else { continue }

            published[provider] = latest
        }
    }

    /// The adapter that could be updated, and the version it is. Nil when that is not known.
    private static func updatablePackage(of agent: ProviderAgent) -> (name: String, installed: ACPAdapterVersion)? {
        guard ProviderAdapterState(agent) == .inUse, !agent.isCustomized,
              let adapter   = agent.adapter,
              let installed = agent.adapterVersion.flatMap(ACPAdapterVersion.init) else { return nil }

        return (adapter.packageName, installed)
    }

    // MARK: - Changes

    @discardableResult
    private func change(
        _ provider: ModelProvider,
        by change : (ProviderRegistry) async throws(ProviderError) -> Void
    ) async -> Bool {
        problems[provider] = nil
        do throws(ProviderError) {
            try await change(registry)
        } catch {
            problems[provider] = error.localizedDescription
            return false
        }
        runs[provider]  = nil
        tests[provider] = nil
        await refresh()
        return true
    }
}
#endif
