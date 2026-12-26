#if os(macOS)
/// How an agent is put on this Mac, to be copied and run by the person: CoCo never runs these. Each name was looked up
/// in the package manager it is from, as anybody can publish one that only sounds right.
nonisolated enum ProviderInstallCommand {

    static func command(for provider: ModelProvider) -> String? {
        switch provider {
        case .antigravity: "brew install --cask antigravity-cli"
        case .claudeCode:  "brew install --cask claude-code"
        case .codex:       "brew install --cask codex"
        case .openCode:    "brew install opencode"
        case .mistral:     "brew install mistral-vibe"
        case .kimi:        "brew install kimi-code"
        // Homebrew no longer has it.
        case .gemini:      "npm install -g @google/gemini-cli"
        case .openAIAPI, .anthropic, .openRouter, .ollama, .cliProxy, .customAPI: nil
        }
    }
}
#endif
