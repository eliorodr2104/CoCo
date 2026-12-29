#if os(macOS)
import AppIntents

// The words are written out: they are read from the source as the app is built.
nonisolated extension SettingsTab: AppEnum {

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Settings Section"

    static let caseDisplayRepresentations: [SettingsTab: DisplayRepresentation] = [
        .general    : "General",
        .appearance : "Appearance",
        .shortcuts  : "Shortcuts",
        .voice      : "Voice & Transcript",
        .projects   : "Projects",
        .git        : "Git & Worktrees",
        .providers  : "Providers",
        .mcpTools   : "Tools & MCP",
        .browser    : "Browser",
        .permissions: "Permissions & Diagnostics",
        .about      : "About",
    ]
}
#endif
