import Foundation

/// Core actions whose keyboard shortcuts are listed in Settings › Shortcuts.
nonisolated enum ShortcutAction: String, CaseIterable, Sendable, Hashable, Codable, Identifiable {

    case newChat
    case sendMessage
    case stopTurn
    case focusComposer
    case modelPicker
    case projectPicker
    case switchFiles
    case searchSidebar
    case commentLines
    case undoAgentChange
    case commandPalette

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newChat:         "New Chat"
        case .sendMessage:     "Send Message"
        case .stopTurn:        "Stop Turn"
        case .focusComposer:   "Focus Composer"
        case .modelPicker:     "Model Picker"
        case .projectPicker:   "Project Picker"
        case .switchFiles:     "Switch Chat and Files"
        case .searchSidebar:   "Search Sidebar"
        case .commentLines:    "Comment on Lines"
        case .undoAgentChange: "Undo Agent Change"
        case .commandPalette:  "Command Palette"
        }
    }

    /// Send follows the ⌘Return preference, and the command palette does not exist yet (`COCO-019`).
    var isRecordable: Bool {
        self != .sendMessage && self != .commandPalette
    }

    var defaultBinding: ShortcutBinding {
        switch self {
        case .newChat:         ShortcutBinding(key: "n", modifiers: .command)
        case .sendMessage:     ShortcutBinding(key: "return", modifiers: [])
        case .stopTurn:        ShortcutBinding(key: ".", modifiers: .command)
        case .focusComposer:   ShortcutBinding(key: "l", modifiers: .command)
        case .modelPicker:     ShortcutBinding(key: "m", modifiers: .command)
        case .projectPicker:   ShortcutBinding(key: "p", modifiers: .command)
        case .switchFiles:     ShortcutBinding(key: "e", modifiers: [.command, .shift])
        case .searchSidebar:   ShortcutBinding(key: "f", modifiers: .command)
        case .commentLines:    ShortcutBinding(key: "c", modifiers: [.command, .option])
        case .undoAgentChange: ShortcutBinding(key: "z", modifiers: [.command, .option])
        case .commandPalette:  ShortcutBinding(key: "k", modifiers: .command)
        }
    }
}
