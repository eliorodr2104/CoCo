/// The panes of Settings, in the order the sidebar has them.
nonisolated enum SettingsTab: String, CaseIterable, Identifiable, Sendable {

    case general
    case appearance
    case shortcuts
    case voice
    case projects
    case git
    case providers
    case mcpTools
    case browser
    case permissions
    case about

    var id: String { rawValue }

    /// The pane a window had open. One that no longer exists, or was never one, is the first.
    init(stored: String) {
        self = Self(rawValue: stored) ?? .general
    }

    var group: SettingsGroup {
        switch self {
        case .general, .appearance, .shortcuts, .voice:       .app
        case .projects, .git:                                 .code
        case .providers, .mcpTools, .browser, .permissions:   .agents
        case .about:                                          .info
        }
    }

    var title: String {
        switch self {
        case .general:     "General"
        case .appearance:  "Appearance"
        case .shortcuts:   "Shortcuts"
        case .voice:       "Voice & Transcript"
        case .projects:    "Projects"
        case .git:         "Git & Worktrees"
        case .providers:   "Providers"
        case .mcpTools:    "Tools & MCP"
        case .browser:     "Browser"
        case .permissions: "Permissions & Diagnostics"
        case .about:       "About"
        }
    }

    var symbolName: String {
        switch self {
        case .general:     "gearshape"
        case .appearance:  "paintpalette"
        case .shortcuts:   "keyboard"
        case .voice:       "mic"
        case .projects:    "folder"
        case .git:         "arrow.triangle.branch"
        case .providers:   "cpu"
        case .mcpTools:    "wrench.and.screwdriver"
        case .browser:     "globe"
        case .permissions: "checkmark.shield"
        case .about:       "info.circle"
        }
    }

    var subtitle: String {
        switch self {
        case .general:     "Sending, new chats and your usage history."
        case .appearance:  "Light or dark, a theme, and the font your code is set in."
        case .shortcuts:   "The keys for CoCo’s own actions."
        case .voice:       "How a chat reads, and dictation."
        case .projects:    "Your folders, and what each one does its own way."
        case .git:         "How a chat’s Details show changes and worktrees."
        case .providers:   "The agents on this Mac, and how CoCo starts them."
        case .mcpTools:    "Servers your agents can take tools from."
        case .browser:     "Where links open."
        case .permissions: "What agents may do without asking, and what their connections did."
        case .about:       "Version, privacy and support."
        }
    }

    /// Whether a project can have its own value for something in it.
    var isScoped: Bool {
        switch self {
        case .general, .shortcuts, .voice: true
        default:                           false
        }
    }
}
