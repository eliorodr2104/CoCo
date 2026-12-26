/// Where the model picker shows a model CLIProxyAPI carries: beside those of whoever made it. Only the place changes,
/// chats with it still go through CLIProxyAPI.
nonisolated enum CLIProxyModelFamily: Sendable {

    /// Who `vendor/model` is from when the model's own name does not say.
    private static let vendors: [String: ModelProvider] = [
        "openai"    : .codex,
        "anthropic" : .claudeCode,
        "google"    : .gemini,
        "mistralai" : .mistral,
        "moonshotai": .kimi,
    ]

    /// The section for the model `id`, given the `providers` that have one already.
    ///
    /// GPT and Claude models always go to Codex and Claude, where people look for them. Gemini models go to Gemini, or
    /// to Antigravity when that is there and Gemini is not. Those of other makers join their agent when it is there, and
    /// otherwise stay under CLIProxyAPI with the names that tell nothing.
    static func section(
        of id       : String,
        in providers: [ModelProvider]
    ) -> ModelProvider {
        let vendor = id.split(separator: "/").dropLast().last.flatMap { vendors[$0.lowercased()] }
        switch ModelInfo.maker(of: id) ?? vendor {
            case .gemini where !providers.contains(.gemini) && providers.contains(.antigravity):
                return .antigravity
            case let maker? where [.codex, .claudeCode, .gemini].contains(maker) || providers.contains(maker):
                return maker
            default:
                return .cliProxy
        }
    }
}
