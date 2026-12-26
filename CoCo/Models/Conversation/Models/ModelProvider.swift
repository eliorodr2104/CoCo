import Foundation

/// ModelProvider identifies a model backend offered in the composer's model picker.
nonisolated enum ModelProvider: String, Sendable, CaseIterable, Codable, Identifiable {

    case antigravity
    case claudeCode
    case codex
    case openCode
    case mistral
    case kimi
    case openAIAPI
    case anthropic
    case gemini
    case openRouter
    case ollama
    case cliProxy
    case customAPI

    var id: String { rawValue }

    var title: String {
        switch self {
            case .antigravity:
                "Antigravity"
            case .openRouter:
                "OpenRouter"
            case .codex:
                "Codex"
            case .openCode:
                "OpenCode"
            case .mistral:
                "Mistral"
            case .kimi:
                "Kimi"
            case .openAIAPI:
                "OpenAI API"
            case .claudeCode:
                "Claude"
            case .anthropic:
                "Anthropic API"
            case .gemini:
                "Gemini"
            case .ollama:
                "Ollama"
            case .cliProxy:
                "CLIProxyAPI"
            case .customAPI:
                "Custom API"
        }
    }

    /// Template brand logo asset name in Assets.xcassets, when bundled.
    var assetName: String? {
        switch self {
            case .antigravity:
                "ProviderAntigravity"
            case .claudeCode, .anthropic:
                "ProviderClaude"
            case .codex, .openAIAPI:
                "ProviderOpenAI"
            case .openCode:
                "ProviderOpenCode"
            case .mistral:
                "ProviderMistral"
            case .kimi:
                "ProviderKimi"
            case .gemini:
                "ProviderGemini"
            case .openRouter:
                "ProviderOpenRouter"
            case .ollama, .cliProxy, .customAPI:
                nil
        }
    }

    /// Short corner badge distinguishing API-key providers from subscription and local backends.
    var badgeText: String? {
        switch self {
            case .openAIAPI, .anthropic, .gemini, .openRouter:
                "API"
            case .antigravity, .claudeCode, .codex, .openCode, .mistral, .kimi, .ollama, .cliProxy, .customAPI:
                nil
        }
    }

    /// SF Symbol shown for this provider in the picker's leading rail when no logo asset is set.
    var symbolName: String {
        switch self {
            case .antigravity:
                "sparkles"
            case .openRouter:
                "point.3.connected.trianglepath.dotted"
            case .codex, .openAIAPI:
                "terminal"
            case .openCode:
                "chevron.left.forwardslash.chevron.right"
            case .mistral:
                "square.grid.3x3.fill"
            case .kimi:
                "moon.fill"
            case .claudeCode:
                "sparkle"
            case .anthropic:
                "a.square"
            case .gemini:
                "sparkles"
            case .ollama:
                "desktopcomputer"
            case .cliProxy:
                "arrow.triangle.branch"
            case .customAPI:
                "server.rack"
        }
    }

    /// What to offer until the agent tells its own models. An empty one leaves the choice to it: which models an
    /// account has is not for CoCo to know. Claude's names always mean its newest ones.
    var defaultModels: [String] {
        switch self {
            case .antigravity, .codex, .gemini, .openCode, .mistral, .kimi, .cliProxy, .customAPI:
                [""]
            case .claudeCode:
                ["", "opus", "sonnet", "haiku"]
            case .openRouter:
                ["google/gemma-3-27b-it:free", "meta-llama/llama-3.3-70b-instruct:free"]
            case .openAIAPI:
                ["gpt-5.4", "gpt-5.4-mini"]
            case .anthropic:
                ["claude-opus-4-6", "claude-sonnet-4-6", "claude-haiku-4-5"]
            case .ollama:
                []
        }
    }
}
