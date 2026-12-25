import Foundation

/// Launch profile describing how to spawn an ACP-compatible agent binary for a `ModelProvider`.
nonisolated struct ACPAgentProfile: Sendable, Hashable, Codable, Identifiable {

    enum BridgeKind: String, Sendable, Hashable, Codable {
        case acp
        case claudeCLI
        case codexCLI
    }

    let provider   : ModelProvider
    var bridge     : BridgeKind
    var displayName: String
    var executable : String
    var arguments  : [String]
    var environment: [String: String]
    var loginHint  : String?
    /// For Codex through a server of the person's; nil is OpenAI's own.
    var modelProvider: CodexModelProvider?

    var id: ModelProvider { provider }

    init(
        provider   : ModelProvider,
        bridge     : BridgeKind = .acp,
        displayName: String? = nil,
        executable : String,
        arguments  : [String] = [],
        environment: [String: String] = [:],
        loginHint  : String? = nil
    ) {
        self.provider    = provider
        self.bridge      = bridge
        self.displayName = displayName ?? provider.title
        self.executable  = executable
        self.arguments   = arguments
        self.environment = environment
        self.loginHint   = loginHint
    }

    /// Default CLI presets that users can override with custom binaries, flags, or env vars.
    static let defaultProfiles: [ModelProvider: ACPAgentProfile] = [
        .antigravity: ACPAgentProfile(
            provider   : .antigravity,
            bridge     : .acp,
            displayName: "Antigravity (ACP)",
            executable : "agy",
            arguments  : ["acp"],
            loginHint  : "agy acp --login"
        ),
        .claudeCode: ACPAgentProfile(
            provider   : .claudeCode,
            bridge     : .claudeCLI,
            displayName: "Claude Code CLI",
            executable : "claude",
            arguments  : [],
            loginHint  : "claude"
        ),
        .codex: ACPAgentProfile(
            provider   : .codex,
            bridge     : .codexCLI,
            displayName: "Codex CLI",
            executable : "codex",
            arguments  : [],
            loginHint  : "codex login"
        ),
        .openCode: ACPAgentProfile(
            provider   : .openCode,
            bridge     : .acp,
            displayName: "OpenCode (ACP)",
            executable : "opencode",
            arguments  : ["acp"],
            loginHint  : "opencode auth login"
        ),
        .mistral: ACPAgentProfile(
            provider   : .mistral,
            bridge     : .acp,
            displayName: "Mistral Vibe (ACP)",
            executable : "vibe-acp",
            arguments  : [],
            loginHint  : "vibe"
        ),
        .kimi: ACPAgentProfile(
            provider   : .kimi,
            bridge     : .acp,
            displayName: "Kimi Code (ACP)",
            executable : "kimi",
            arguments  : ["acp"],
            loginHint  : "kimi"
        ),
        .gemini: ACPAgentProfile(
            provider   : .gemini,
            bridge     : .acp,
            displayName: "Gemini (ACP)",
            executable : "gemini",
            arguments  : ["--acp"]
        ),
    ]
}
