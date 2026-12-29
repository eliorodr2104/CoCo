import Foundation

/// What a command is about, as far as its name and description tell. No agent says it, so it only picks an icon and
/// a word, and decides nothing.
nonisolated enum AgentCommandKind: String, Sendable, Hashable, CaseIterable {

    /// The chat itself and what fills its context.
    case session
    /// A skill or a workflow, the agent's own or one the person added.
    case skill
    /// What an MCP server offers.
    case tool
    /// The agent and how it is set up.
    case settings
    case general

    private static let sessionNames: Set<String> = [
        "branch", "clear", "compact", "context", "copy", "cost", "exit", "export", "fork", "new", "quit", "rename",
        "resume", "rewind", "stats", "status", "summarize", "undo", "usage",
    ]
    private static let settingsNames: Set<String> = [
        "agents", "approvals", "config", "doctor", "effort", "fast", "help", "hooks", "ide", "keybindings", "login",
        "logout", "mcp", "memory", "model", "output-style", "permissions", "plugin", "privacy-settings", "sandbox",
        "settings", "skills", "statusline", "terminal-setup", "theme", "vim",
    ]
    private static let skillNames: Set<String> = [
        "batch", "code-review", "debug", "init", "insights", "loop", "pr-comments", "release-notes", "review",
        "security-review", "simplify",
    ]

    /// `key` is the name in lower case.
    init(
        key   : String,
        detail: String?
    ) {
        let detail = detail?.lowercased() ?? ""

        self = if key.hasPrefix("mcp__") || key.hasPrefix("mcp:") || key.hasSuffix(":mcp") || detail.contains("(mcp)") {
            .tool
        } else if Self.sessionNames.contains(key) {
            .session
        } else if Self.settingsNames.contains(key) {
            .settings
        } else if Self.skillNames.contains(key)
                    // A plugin's, or one in a folder of the person's own.
                    || key.contains(":") || detail.hasSuffix("(user)") || detail.hasSuffix("(project)")
                    || detail.contains("skill") || detail.contains("workflow") {
            .skill
        } else {
            .general
        }
    }
}
