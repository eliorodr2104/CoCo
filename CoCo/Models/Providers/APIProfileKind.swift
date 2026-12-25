/// A server other than Claude's and OpenAI's own that chats can go to. Each kind keeps its own settings and key.
nonisolated enum APIProfileKind: String, Sendable, CaseIterable {
    case cliProxy
    case ollama
    case openRouter
    case custom

    init?(provider: ModelProvider) {
        guard let kind = Self.allCases.first(where: { $0.provider == provider }) else { return nil }
        self = kind
    }

    var provider: ModelProvider {
        switch self {
            case .cliProxy:   .cliProxy
            case .ollama:     .ollama
            case .openRouter: .openRouter
            case .custom:     .customAPI
        }
    }

    var title: String { provider.title }

    /// Where it listens unless told otherwise. Only offered: nothing is asked of it until the person saves it.
    var suggestedBaseURL: String {
        switch self {
            case .cliProxy:   "http://localhost:8317"
            case .ollama:     "http://localhost:11434"
            case .openRouter: "https://openrouter.ai/api"
            case .custom:     ""
        }
    }

    var needsKey: Bool { self == .openRouter }

    var fileName: String {
        self == .cliProxy ? "cli-proxy.json" : "api-profile-\(rawValue).json"
    }

    /// Two profiles on one server each have a key of their own. The first is the name earlier versions saved with.
    var keychainScope: String {
        self == .cliProxy ? "cliproxy" : "api-\(rawValue)"
    }
}
