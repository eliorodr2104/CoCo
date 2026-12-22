import Foundation
import Testing
@testable import CoCo

@Suite("ACPAdapterRecommendation")
struct ACPAdapterRecommendationTests {

    @Test("Maps Claude Code and Codex to official @agentclientprotocol packages")
    func officialAdapterMappings() {
        let claude = ACPAdapterRecommendation.recommendation(for: .claudeCode)
        #expect(claude?.packageName == "@agentclientprotocol/claude-agent-acp")
        #expect(claude?.executableName == "claude-agent-acp")
        #expect(claude?.installArguments == ["install", "-g", "@agentclientprotocol/claude-agent-acp"])
        #expect(claude?.makeACPProfile().bridge == .acp)

        let codex = ACPAdapterRecommendation.recommendation(for: .codex)
        #expect(codex?.packageName == "@agentclientprotocol/codex-acp")
        #expect(codex?.executableName == "codex-acp")
        #expect(codex?.installArguments == ["install", "-g", "@agentclientprotocol/codex-acp"])
        #expect(codex?.makeACPProfile().bridge == .acp)
    }

    @Test("Returns nil for providers that already use native ACP or APIs")
    func excludesNativeAndAPIProviders() {
        #expect(ACPAdapterRecommendation.recommendation(for: .antigravity) == nil)
        #expect(ACPAdapterRecommendation.recommendation(for: .gemini) == nil)
        #expect(ACPAdapterRecommendation.recommendation(for: .openAIAPI) == nil)
        #expect(ACPAdapterRecommendation.recommendation(for: .anthropic) == nil)
        #expect(ACPAdapterRecommendation.recommendation(for: .openRouter) == nil)
        #expect(ACPAdapterRecommendation.recommendation(for: .ollama) == nil)
    }
}
