/// How the chats of an API profile are carried: through a local CLI tool or directly over HTTP.
nonisolated enum APIRunner: String, Sendable, Codable, CaseIterable {
    case claude
    case codex
    case direct

    var title: String {
        switch self {
            case .claude: ModelProvider.claudeCode.title
            case .codex:  ModelProvider.codex.title
            case .direct: "Direct API"
        }
    }

    /// True when the runner launches a local CLI executable (`claude` or `codex`).
    var requiresLocalTool: Bool {
        self != .direct
    }

    /// Whose launch profile it is started with; `.direct` runs directly and uses no local tool profile.
    var provider: ModelProvider {
        switch self {
            case .claude: .claudeCode
            case .codex:  .codex
            case .direct: .cliProxy
        }
    }

    var bridge: ProviderProfile.BridgeKind {
        switch self {
            case .claude: .claudeCLI
            case .codex:  .codexCLI
            case .direct: .openAICompatible
        }
    }
}
