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
    private(set) var tests     : [ModelProvider: ProviderTest] = [:]
    /// Those whose adapter npm is installing.
    private(set) var installing: Set<ModelProvider> = []
    /// What went wrong with the last thing asked for one.
    private(set) var problems  : [ModelProvider: String] = [:]

    @ObservationIgnored
    private let registry: ProviderRegistry

    @ObservationIgnored
    private let diagnostics: ProviderDiagnosticsStore

    @ObservationIgnored
    private let settling: Duration

    /// The test each agent waits for. One that began before its settings changed says nothing about it now.
    @ObservationIgnored
    private var runs: [ModelProvider: UUID] = [:]

    // What the pane last showed, for it to start from there when it is opened again.
    private static weak var shownRegistry: ProviderRegistry?
    private static var shown = ProviderListState()

    init(
        registry   : ProviderRegistry,
        diagnostics: ProviderDiagnosticsStore,
        settling   : Duration = ProviderListModel.settling
    ) {
        self.registry    = registry
        self.diagnostics = diagnostics
        self.settling    = settling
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
        let result = await Self.connect(to: provider, through: registry, as: run)
        guard runs[provider] == run else { return }

        tests[provider] = result
        await refresh()
    }

    @concurrent
    private nonisolated static func connect(
        to provider     : ModelProvider,
        through registry: ProviderRegistry,
        as id           : UUID
    ) async -> ProviderTest {
        do throws(ProviderError) {
            let client = try await registry.connect(provider: provider, for: id)
            // Codex tells as it connects. The others only when a session is opened, which asks nothing of the model.
            if await registry.connectedProfile(for: provider)?.bridge != .codexCLI {
                _ = try await client.newSession(
                    cwd       : FileManager.default.temporaryDirectory.path(percentEncoded: false),
                    mcpServers: []
                )
            }
            await registry.endTurn(id)
            return .connected
        } catch {
            let result = ProviderTest(error: error)
            // Signed out, it only looks again when it is started again.
            if result == .signInRequired {
                await registry.endSignedOutTurn(id)
            } else {
                await registry.endTurn(id)
            }
            return result
        }
    }

    // MARK: - How it is started

    func save(_ profile: ProviderProfile) async {
        await change(profile.provider) { registry throws(ProviderError) in try await registry.setProfile(profile) }
    }

    func reset(_ provider: ModelProvider) async {
        await change(provider) { registry throws(ProviderError) in await registry.resetProfile(for: provider) }
    }

    func useAdapter(of provider: ModelProvider) async {
        guard let adapter = ACPAdapterRecommendation.recommendation(for: provider) else { return }

        await save(adapter.makeACPProfile())
    }

    /// Runs npm: only once the person has seen the command and agreed to it.
    func installAdapter(of provider: ModelProvider) async {
        guard let adapter = ACPAdapterRecommendation.recommendation(for: provider),
              installing.insert(provider).inserted else { return }

        defer { installing.remove(provider) }
        problems[provider] = nil
        do {
            _ = try await ACPAdapterInstaller.install(adapter)
            await useAdapter(of: provider)
        } catch {
            problems[provider] = error.localizedDescription
        }
    }

    private func change(
        _ provider: ModelProvider,
        by change : (ProviderRegistry) async throws(ProviderError) -> Void
    ) async {
        problems[provider] = nil
        do throws(ProviderError) {
            try await change(registry)
        } catch {
            problems[provider] = error.localizedDescription
            return
        }
        runs[provider]  = nil
        tests[provider] = nil
        await refresh()
    }
}
#endif
