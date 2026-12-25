import Foundation

/// Verified official `@agentclientprotocol` stdio adapters recommended to upgrade CLI-based
/// providers (`Claude Code`, `Codex`) to native bidirectional ACP.
nonisolated struct ACPAdapterRecommendation: Sendable, Hashable, Identifiable {

    let provider      : ModelProvider
    let packageName   : String
    let executableName: String
    let displayName   : String
    let summary       : String
    let loginHint     : String?

    var id: ModelProvider { provider }

    var installCommand: String {
        "npm install -g \(packageName)"
    }

    var installArguments: [String] {
        ["install", "-g", packageName]
    }

    func makeACPProfile() -> ProviderProfile {
        ProviderProfile(
            provider   : provider,
            bridge     : .acp,
            displayName: displayName,
            executable : executableName,
            arguments  : [],
            loginHint  : loginHint
        )
    }

    static let all: [ModelProvider: ACPAdapterRecommendation] = [
        .claudeCode: ACPAdapterRecommendation(
            provider      : .claudeCode,
            packageName   : "@agentclientprotocol/claude-agent-acp",
            executableName: "claude-agent-acp",
            displayName   : "Claude Code (ACP)",
            summary       : "Connects Claude Code via ACP for native streaming, approvals, session options, and MCP.",
            loginHint     : "claude"
        ),
        .codex: ACPAdapterRecommendation(
            provider      : .codex,
            packageName   : "@agentclientprotocol/codex-acp",
            executableName: "codex-acp",
            displayName   : "Codex (ACP)",
            summary       : "Connects Codex via ACP for native streaming, approvals, session options, and MCP.",
            loginHint     : "codex login"
        ),
    ]

    static func recommendation(for provider: ModelProvider) -> ACPAdapterRecommendation? {
        all[provider]
    }
}
