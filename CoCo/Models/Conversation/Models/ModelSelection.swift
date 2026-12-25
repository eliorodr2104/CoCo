import Foundation

/// ModelSelection identifies the provider, model identifier, and reasoning effort used for a conversation.
nonisolated struct ModelSelection: Sendable, Hashable, Codable {

    static let `default`: ModelSelection = ModelSelection(
        provider: .codex,
        model   : "",
        effort  : .medium
    )

    var provider: ModelProvider
    var model   : String
    var effort  : ReasoningEffort

    init(
        provider: ModelProvider,
        model   : String,
        effort  : ReasoningEffort = .medium
    ) {
        self.provider = provider
        self.model    = model
        self.effort   = effort
    }

    /// Returns the reasoning effort levels supported by `provider` and `model`.
    static func supportedEfforts(
        provider: ModelProvider,
        model   : String
    ) -> [ReasoningEffort] {
        switch provider {
            case .antigravity:
                [.low, .medium, .high]
            case .codex, .openAIAPI:
                ReasoningEffort.allCases
            case .claudeCode, .anthropic:
                [.low, .medium, .high, .xhigh, .max]
            case .gemini:
                [.low, .medium, .high]
            case .ollama:
                [.low, .high]
            case .openRouter, .openCode, .mistral, .kimi, .cliProxy, .customAPI:
                []
        }
    }

    /// The effort to ask for, or `nil` when the provider does not take this one.
    var acceptedEffort: ReasoningEffort? {
        Self.supportedEfforts(provider: provider, model: model).contains(effort) ? effort : nil
    }

    /// Returns this selection using the lowest effort supported by its model.
    func quickest() -> ModelSelection {
        var copy = self
        if let lowest = Self.supportedEfforts(
            provider: provider,
            model   : model
        ).first {
            copy.effort = lowest
        }
        return copy
    }
}
