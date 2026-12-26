import Testing
@testable import CoCo

@Suite("Where the models of CLIProxyAPI are shown")
struct CLIProxyModelFamilyTests {

    @Test("GPT and Claude models are with Codex and Claude, whether or not those are there", arguments: [
        ("gpt-5.4", ModelProvider.codex), ("GPT-5.4-mini", .codex), ("o1", .codex), ("o3-pro", .codex), ("o4-mini", .codex),
        ("codex-mini-latest", .codex), ("openai/gpt-5", .codex), ("openai/new-thing", .codex), ("openrouter/openai/o3", .codex),
        ("claude-opus-4-6", .claudeCode), ("claude-sonnet-5-5[1m]", .claudeCode), ("anthropic/claude-haiku-4-5", .claudeCode),
        ("Anthropic/new-thing", .claudeCode),
        // Whoever serves it, it is the maker's.
        ("google/claude-opus-4-6", .claudeCode),
    ])
    func always(id: String, section: ModelProvider) {
        #expect(CLIProxyModelFamily.section(of: id, in: [.cliProxy]) == section)
        #expect(CLIProxyModelFamily.section(of: id, in: ModelProvider.allCases) == section)
    }

    @Test("Gemini models are with Antigravity only where that is there and Gemini is not", arguments: ["gemini-2.5-pro", "google/gemini-3-flash", "google/gemma-3"])
    func gemini(id: String) {
        #expect(CLIProxyModelFamily.section(of: id, in: [.cliProxy]) == .gemini)
        #expect(CLIProxyModelFamily.section(of: id, in: [.antigravity, .cliProxy]) == .antigravity)
        #expect(CLIProxyModelFamily.section(of: id, in: [.antigravity, .gemini, .cliProxy]) == .gemini)
    }

    @Test("Others join their agent where it is there, and stay with CLIProxyAPI otherwise")
    func others() {
        for (id, agent) in [("kimi-k2", ModelProvider.kimi), ("moonshotai/k2", .kimi), ("mistral-large", .mistral), ("mistralai/devstral", .mistral)] {
            #expect(CLIProxyModelFamily.section(of: id, in: [.codex, .cliProxy]) == .cliProxy)
            #expect(CLIProxyModelFamily.section(of: id, in: [agent, .cliProxy]) == agent)
        }
        for id in ["grok-4", "xai/grok-4", "qwen3-coder", "my-model", "", "/", "openai/"] {
            #expect(CLIProxyModelFamily.section(of: id, in: ModelProvider.allCases) == .cliProxy, "\(id)")
        }
    }
}
