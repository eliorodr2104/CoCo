#if os(macOS)
import Testing
@testable import CoCo

@Suite("Provider list state")
struct ProviderListStateTests {

    private func agents(_ status: ProviderDiscoveryResult.Status) -> [ModelProvider: ProviderAgent] {
        let result = ProviderDiscoveryResult(
            provider    : .codex,
            bridge      : .codexCLI,
            displayName : "Codex",
            executable  : "codex",
            resolvedPath: nil,
            status      : status
        )
        return [.codex: ProviderAgent(result: result)]
    }

    @Test("It loads once, and is never empty again while it is read anew")
    func phases() {
        var list = ProviderListState()
        #expect(list.phase == .loading)

        let first = list.begin()
        #expect(list.phase == .loading)
        list.finish(first, with: agents(.missing))
        #expect(list.phase == .ready)

        let second = list.begin()
        #expect(list.phase == .refreshing)
        #expect(list.agents == agents(.missing))
        list.finish(second, with: agents(.ready))
        #expect(list.phase == .ready)
        #expect(list.agents == agents(.ready))
    }

    @Test("A reading that a later one overtook does not bring the past back")
    func overtaken() {
        var list = ProviderListState()
        let (slow, quick) = (list.begin(), list.begin())
        list.finish(quick, with: agents(.ready))
        #expect(list.phase == .ready)
        list.finish(slow, with: agents(.missing))
        #expect(list.agents == agents(.ready))
        #expect(list.phase == .ready)
    }

    @Test("The first of two readings is shown while the second goes on")
    func inOrder() {
        var list = ProviderListState()
        let (one, two) = (list.begin(), list.begin())
        list.finish(one, with: agents(.missing))
        #expect(list.phase == .refreshing)
        #expect(!list.agents.isEmpty)
        list.finish(two, with: agents(.ready))
        #expect(list.phase == .ready)
    }
}
#endif
