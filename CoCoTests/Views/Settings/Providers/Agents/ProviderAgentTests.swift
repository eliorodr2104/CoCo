#if os(macOS)
import Testing
@testable import CoCo

@Suite("Provider agent")
struct ProviderAgentTests {

    @Test("The order is known before anything is looked for: agents CoCo can start, then the others, and no server")
    func order() {
        #expect(ProviderAgent.order == [
            .antigravity, .claudeCode, .codex, .openCode, .mistral, .kimi, .gemini, .openAIAPI, .anthropic,
        ])
    }

    @Test("Agents are counted by how they stand, and those that cannot be used yet are not")
    func tally() {
        let tally = ProviderTally([.ready, .checking, .connected, .signInRequired, .failed, .notRunnable, .notFound, .notSetUp])
        #expect(tally.connected == 1)
        #expect(tally.ready == 2)
        #expect(tally.attention == 3)
        #expect(tally.notFound == 1)
        #expect(ProviderTally([]) == ProviderTally([.notSetUp]))
    }

    @Test("Only what the person changed is theirs: neither the presets nor an adapter is")
    func customized() {
        func agent(_ profile: ProviderProfile?) -> ProviderAgent {
            let result = ProviderDiscoveryResult(
                provider: .codex, bridge: profile?.bridge, displayName: "Codex", executable: "codex", resolvedPath: nil, status: .missing
            )
            return ProviderAgent(result: result, profile: profile)
        }
        guard let preset = ProviderProfile.defaultProfiles[.codex],
              let adapter = ACPAdapterRecommendation.recommendation(for: .codex)?.makeACPProfile() else {
            Issue.record("Codex has no preset or no adapter")
            return
        }
        var changed = preset
        changed.arguments = ["--verbose"]

        #expect(!agent(nil).isCustomized)
        #expect(!agent(preset).isCustomized)
        #expect(!agent(adapter).isCustomized)
        #expect(agent(adapter).isUsingAdapter)
        #expect(agent(changed).isCustomized)
        #expect(agent(changed).commandLine == "codex --verbose")
        #expect(agent(changed).place == "codex")
    }
}
#endif
