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
            case .openRouter, .ollama:
                nil
        }
    }

    /// Short corner badge distinguishing API-key providers from subscription and local backends.
    var badgeText: String? {
        switch self {
            case .openAIAPI, .anthropic, .gemini, .openRouter:
                "API"
            case .antigravity, .claudeCode, .codex, .openCode, .mistral, .kimi, .ollama:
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
        }
    }

    /// Fallback model identifiers used before a live provider catalogue is loaded.
    var defaultModels: [String] {
        switch self {
            case .antigravity:
                ["antigravity-pro", "antigravity-flash"]
            case .openRouter:
                ["google/gemma-3-27b-it:free", "meta-llama/llama-3.3-70b-instruct:free"]
            case .codex, .openAIAPI:
                ["gpt-5.4", "gpt-5.4-mini"]
            case .claudeCode, .anthropic:
                ["claude-opus-4-6", "claude-sonnet-4-6", "claude-haiku-4-5"]
            case .gemini:
                ["gemini-2.5-pro", "gemini-2.5-flash"]
            case .openCode:
                []
            case .mistral:
                ["mistral-large-latest"]
            case .kimi:
                ["kimi-k3"]
            case .ollama:
                []
        }
    }
}
