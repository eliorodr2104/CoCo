/// One thing there is to set. The rows take their titles from here, so the search only finds what a pane really shows.
nonisolated enum SettingsItem: Hashable, Identifiable, Sendable {

    case sendWithCommandReturn
    case usageOnNewChat
    case usageHistory
    case importedSessions
    case guidedSetup

    case appearanceMode
    case theme
    case codeFont
    case codeSize
    case codeLineSpacing
    case ligatures
    case tabWidth
    case indentWithSpaces
    case softWrap
    case lineNumbers
    case invisibles
    case openFiles

    case shortcut(ShortcutAction)

    case timestamps
    case toolSteps
    case bodyTextSize
    case voiceInput

    case knownProjects
    case projectOverrides
    case findProjects

    case detailsComparison
    case worktreeBase
    case worktreeFolder
    case diffLayout
    case worktrees

    case agent(ModelProvider)
    case proxyServer
    case proxyKey
    case proxyConnection
    case proxyManagementKey

    case mcpServers
    case addMCPServer

    case openLinks
    case isolatedPreview
    case agentBrowser

    case safeReads
    case savedRules
    case diagnostics

    case version
    case softwareUpdate
    case privacy
    case support

    static let all: [SettingsItem] = [
        .sendWithCommandReturn, .usageOnNewChat, .usageHistory, .importedSessions, .guidedSetup,
        .appearanceMode, .theme,
        .codeFont, .codeSize, .codeLineSpacing, .ligatures, .tabWidth, .indentWithSpaces, .softWrap, .lineNumbers, .invisibles,
        .openFiles,
    ] + ShortcutAction.allCases.map(SettingsItem.shortcut) + [
        .timestamps, .toolSteps, .bodyTextSize, .voiceInput,
        .knownProjects, .projectOverrides, .findProjects,
        .detailsComparison, .worktreeBase, .worktreeFolder, .diffLayout, .worktrees,
    ] + ModelProvider.allCases.map(SettingsItem.agent) + [
        .proxyServer, .proxyKey, .proxyConnection, .proxyManagementKey,
        .mcpServers, .addMCPServer,
        .openLinks, .isolatedPreview, .agentBrowser,
        .safeReads, .savedRules, .diagnostics,
        .version, .softwareUpdate, .privacy, .support,
    ]

    var id: Self { self }

    var tab: SettingsTab {
        switch self {
        case .sendWithCommandReturn, .usageOnNewChat, .usageHistory, .importedSessions, .guidedSetup: .general
        case .appearanceMode, .theme,
             .codeFont, .codeSize, .codeLineSpacing, .ligatures,
             .tabWidth, .indentWithSpaces, .softWrap, .lineNumbers, .invisibles, .openFiles:          .appearance
        case .shortcut:                                                                               .shortcuts
        case .timestamps, .toolSteps, .bodyTextSize, .voiceInput:                                     .voice
        case .knownProjects, .projectOverrides, .findProjects:                                        .projects
        case .detailsComparison, .worktreeBase, .worktreeFolder, .diffLayout, .worktrees:             .git
        case .agent, .proxyServer, .proxyKey, .proxyConnection, .proxyManagementKey:                  .providers
        case .mcpServers, .addMCPServer:                                                              .mcpTools
        case .openLinks, .isolatedPreview, .agentBrowser:                                             .browser
        case .safeReads, .savedRules, .diagnostics:                                                   .permissions
        case .version, .softwareUpdate, .privacy, .support:                                           .about
        }
    }

    var title: String {
        switch self {
        case .sendWithCommandReturn: "Send messages with ⌘Return"
        case .usageOnNewChat:        "Show usage dashboard on new chat"
        case .usageHistory:          "Usage history"
        case .importedSessions:      "Usage from Claude and Codex"
        case .guidedSetup:           "Guided setup"
        case .appearanceMode:        "Mode"
        case .theme:                 "Theme"
        case .shortcut(let action):  action.title
        case .timestamps:            "Show message timestamps"
        case .toolSteps:             "Expand tool steps automatically"
        case .bodyTextSize:          "Body text size"
        case .voiceInput:            "Voice input"
        case .codeFont:              "Code font"
        case .codeSize:              "Code size"
        case .codeLineSpacing:       "Code line spacing"
        case .ligatures:             "Font ligatures"
        case .tabWidth:              "Tab width"
        case .indentWithSpaces:      "Indent with spaces"
        case .softWrap:              "Soft wrap"
        case .lineNumbers:           "Show line numbers"
        case .invisibles:            "Show invisibles"
        case .openFiles:             "Open files in a new tab with"
        case .knownProjects:         "Known Projects"
        case .projectOverrides:      "Project Overrides"
        case .findProjects:          "Find my projects"
        case .detailsComparison:     "Details opens on"
        case .worktreeBase:          "New worktrees start from"
        case .worktreeFolder:        "New worktrees go"
        case .diffLayout:            "Diff layout"
        case .worktrees:             "Parallel tasks use"
        case .agent(let provider):   provider.title
        case .proxyServer:           "Use in chats"
        case .proxyKey:              "Profile API Key"
        case .proxyConnection:       "Profile Connection"
        case .proxyManagementKey:    "Management Key"
        case .mcpServers:            "Configured Servers"
        case .addMCPServer:          "Add MCP Server"
        case .openLinks:             "Open links in"
        case .isolatedPreview:       "Prefer an isolated preview"
        case .agentBrowser:          "Agent browser control"
        case .safeReads:             "Allow safe reads automatically"
        case .savedRules:            "Saved Project Rules"
        case .diagnostics:           "Redacted Diagnostics"
        case .version:               "Version"
        case .softwareUpdate:        "Software Update"
        case .privacy:               "Local-First Privacy"
        case .support:               "Support"
        }
    }

    /// Other words people look for it with.
    var keywords: String {
        switch self {
        case .sendWithCommandReturn: "composer enter newline keyboard"
        case .usageOnNewChat:        "statistics chart turns tokens"
        case .usageHistory:          "export clear statistics turns tokens heatmap"
        case .importedSessions:      "import sessions turns remove"
        case .guidedSetup:           "onboarding set up agents welcome"
        case .appearanceMode:        "light dark system night appearance"
        case .theme:                 "color colour palette accent " + CoCoTheme.allCases.map(\.title).joined(separator: " ")
        case .shortcut:              "keyboard key binding hotkey"
        case .timestamps:            "time clock transcript"
        case .toolSteps:             "disclosure collapse transcript"
        case .bodyTextSize:          "font points transcript zoom"
        case .voiceInput:            "dictation microphone speech"
        case .codeFont:              "editor typeface family monospaced"
        case .codeSize:              "editor font points"
        case .codeLineSpacing:       "editor font leading height"
        case .ligatures:             "editor code arrows operators symbols JetBrains Mono Fira Code"
        case .tabWidth:              "editor indentation columns size"
        case .indentWithSpaces:      "editor indentation tabs"
        case .softWrap:              "editor long lines word wrapping horizontal scroll"
        case .lineNumbers:           "editor gutter"
        case .invisibles:            "editor whitespace spaces tabs hidden characters"
        case .openFiles:             "editor single double click preview temporary permanent sidebar tree"
        case .knownProjects:         "folder repository remote"
        case .projectOverrides:      "inherit scope reset preferred provider"
        case .findProjects:          "discover folder add"
        case .detailsComparison:     "git comparison changes uncommitted staged against main diff inspector"
        case .worktreeBase:          "git branch base commit"
        case .worktreeFolder:        "git folder location path"
        case .diffLayout:            "unified side by side changes"
        case .worktrees:             "checkout isolated branch"
        case .agent:                 "agent executable path arguments launch profile login ACP CLI adapter API server"
        case .proxyServer:           "API profile proxy CLIProxyAPI Ollama OpenRouter custom local base URL address server Claude Codex enable"
        case .proxyKey:              "proxy keychain secret"
        case .proxyConnection:       "proxy server test models status"
        case .proxyManagementKey:    "CLIProxyAPI proxy keychain secret account limits quota usage pool"
        case .mcpServers:            "tools stdio HTTP SSE enable delete"
        case .addMCPServer:          "tools stdio HTTP SSE command environment variable header secret keychain"
        case .openLinks:             "default browser safari"
        case .isolatedPreview:       "cookies web"
        case .agentBrowser:          "automation web"
        case .safeReads:             "approval ask read-only policy"
        case .savedRules:            "allow deny revoke approval"
        case .diagnostics:           "log events report connection"
        case .version:               "build number"
        case .softwareUpdate:        "check for updates new version upgrade download install restart release"
        case .privacy:               "telemetry analytics keychain data"
        case .support:               "diagnostics report data folder"
        }
    }
}
