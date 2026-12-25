/// The command line tool that carries the chats of an API profile, with its tools and approvals.
nonisolated enum APIRunner: String, Sendable, Codable, CaseIterable {
    case claude
    case codex

    var title: String { provider.title }

    /// Whose launch profile it is started with.
    var provider: ModelProvider {
        switch self {
            case .claude: .claudeCode
            case .codex:  .codex
        }
    }

    var bridge: ACPAgentProfile.BridgeKind {
        switch self {
            case .claude: .claudeCLI
            case .codex:  .codexCLI
        }
    }
}
