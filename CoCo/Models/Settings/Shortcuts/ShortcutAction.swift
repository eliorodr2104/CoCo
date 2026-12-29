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
    case increaseFontSize
    case decreaseFontSize
    case resetFontSize
    case toggleComment
    case duplicateLine
    case moveLineUp
    case moveLineDown
    case findInFile
    case findNext
    case findPrevious
    case goToLine
    case saveFile
    case closeTab
    case closeAllTabs
    case previousTab
    case nextTab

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
        case .increaseFontSize: "Increase Font Size"
        case .decreaseFontSize: "Decrease Font Size"
        case .resetFontSize:    "Reset Font Size"
        case .toggleComment:    "Toggle Line Comment"
        case .duplicateLine:    "Duplicate Line or Selection"
        case .moveLineUp:       "Move Line Up"
        case .moveLineDown:     "Move Line Down"
        case .findInFile:       "Find in File"
        case .findNext:         "Find Next"
        case .findPrevious:     "Find Previous"
        case .goToLine:         "Go to Line"
        case .saveFile:         "Save File"
        case .closeTab:         "Close Tab"
        case .closeAllTabs:     "Close All Tabs"
        case .previousTab:      "Show Previous Tab"
        case .nextTab:          "Show Next Tab"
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
        case .increaseFontSize: ShortcutBinding(key: "=", modifiers: .command)
        case .decreaseFontSize: ShortcutBinding(key: "-", modifiers: .command)
        case .resetFontSize:    ShortcutBinding(key: "0", modifiers: .command)
        case .toggleComment:    ShortcutBinding(key: "/", modifiers: .command)
        case .duplicateLine:    ShortcutBinding(key: "d", modifiers: .command)
        case .moveLineUp:       ShortcutBinding(key: "[", modifiers: [.command, .option])
        case .moveLineDown:     ShortcutBinding(key: "]", modifiers: [.command, .option])
        case .findInFile:       ShortcutBinding(key: "f", modifiers: .command)
        case .findNext:         ShortcutBinding(key: "g", modifiers: .command)
        case .findPrevious:     ShortcutBinding(key: "g", modifiers: [.command, .shift])
        case .goToLine:         ShortcutBinding(key: "g", modifiers: .control)
        case .saveFile:         ShortcutBinding(key: "s", modifiers: .command)
        case .closeTab:         ShortcutBinding(key: "w", modifiers: .command)
        case .closeAllTabs:     ShortcutBinding(key: "w", modifiers: [.command, .shift])
        case .previousTab:      ShortcutBinding(key: "[", modifiers: [.command, .shift])
        case .nextTab:          ShortcutBinding(key: "]", modifiers: [.command, .shift])
        }
    }

    /// Whether both may have one combination. Find in File takes it while the text has the keyboard, Search Sidebar elsewhere.
    func shares(with other: ShortcutAction) -> Bool {
        Set([self, other]) == [.findInFile, .searchSidebar]
    }
}
