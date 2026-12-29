#if os(macOS)
import AppIntents

/// What Shortcuts and Spotlight offer of CoCo without any setup.
nonisolated struct CoCoAppShortcuts: AppShortcutsProvider {

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent : NewChatIntent(),
            phrases: [
                "New chat in \(.applicationName)",
                "Start a new chat in \(.applicationName)",
            ],
            shortTitle     : "New Chat",
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent : SwitchWorkspaceModeIntent(),
            phrases: [
                "Switch \(.applicationName) workspace mode",
                "Switch \(.applicationName) to \(\.$mode)",
                "Show \(\.$mode) in \(.applicationName)",
            ],
            shortTitle     : "Switch Mode",
            systemImageName: "rectangle.2.swap"
        )
        AppShortcut(
            intent : OpenSettingsIntent(),
            phrases: [
                "Open \(.applicationName) settings",
                "Show settings in \(.applicationName)",
            ],
            shortTitle     : "Settings",
            systemImageName: "gearshape"
        )
        AppShortcut(
            intent : ToggleDetailsIntent(),
            phrases: [
                "Toggle details in \(.applicationName)",
                "Toggle the \(.applicationName) details pane",
            ],
            shortTitle     : "Toggle Details",
            systemImageName: "sidebar.right"
        )
        AppShortcut(
            intent : SearchFilesIntent(),
            phrases: [
                "Search files in \(.applicationName)",
                "Find a file in \(.applicationName)",
            ],
            shortTitle     : "Search Files",
            systemImageName: "doc.text.magnifyingglass"
        )
    }
}
#endif
