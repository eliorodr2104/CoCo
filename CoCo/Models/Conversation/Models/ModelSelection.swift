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
    /// The agent's name for the permission mode that was chosen. Nil is the one its sessions begin in.
    var permissionMode: String?

    init(
        provider      : ModelProvider,
        model         : String,
        effort        : ReasoningEffort = .medium,
        permissionMode: String? = nil
    ) {
        self.provider       = provider
        self.model          = model
        self.effort         = effort
        self.permissionMode = permissionMode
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
                ReasoningEffort.presets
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

    /// The effort to ask for, or `nil` when the provider does not take this one. `offered` are the levels the agent
    /// told for the model; the tool that carries an API profile only knows its own maker's models.
    func acceptedEffort(offered: [ReasoningEffort] = []) -> ReasoningEffort? {
        let isOffered = APIProfileKind(provider: provider) == nil && offered.contains(effort)
        return isOffered || Self.supportedEfforts(provider: provider, model: model).contains(effort) ? effort : nil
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
