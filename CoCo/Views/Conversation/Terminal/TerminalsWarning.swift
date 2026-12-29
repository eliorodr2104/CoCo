#if os(macOS)
import AppKit

/// What is asked before something that was asked for ends terminals that still run. Without any, nothing is.
nonisolated enum TerminalsWarning {

    case quit
    case restart
    case deleteChat
    case removeProject

    func title(for count: Int) -> String {
        count == 1 ? "1 terminal is still running" : "\(count) terminals are still running"
    }

    func message(for count: Int) -> String {
        let them = count == 1 ? "it" : "them"
        return switch self {
        case .quit:          "Quitting will end \(them)."
        case .restart:       "Restarting for the update will end \(them)."
        case .deleteChat:    "Deleting the chat will end \(them)."
        case .removeProject: "Removing the project will end \(them)."
        }
    }

    func action(for count: Int) -> String {
        switch self {
        case .quit:          "Quit"
        case .restart:       count == 1 ? "Restart & End Terminal" : "Restart & End Terminals"
        case .deleteChat:    count == 1 ? "Delete Chat & Stop Terminal" : "Delete Chat & Stop Terminals"
        case .removeProject: count == 1 ? "Remove Project & Stop Terminal" : "Remove Project & Stop Terminals"
        }
    }

    @MainActor
    func alert(for count: Int) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle      = .warning
        alert.messageText     = title(for: count)
        alert.informativeText = message(for: count)
        alert.addButton(withTitle: action(for: count))
        alert.addButton(withTitle: "Cancel")
        return alert
    }

    /// Whether to go on with it. `ask` shows the alert, and says whether its first button was pressed.
    @MainActor
    func isAccepted(
        running count: Int,
        ask          : @MainActor (NSAlert) -> Bool = { $0.runModal() == .alertFirstButtonReturn }
    ) -> Bool {
        count == 0 || ask(alert(for: count))
    }
}
#endif
