#if os(macOS)
import Foundation

extension ShellModel {

    /// Whose terminals are on screen: the open chat's, in its project's folder.
    var terminalScope: TerminalScope {
        let id = conversation.conversationID
        return TerminalScope(threadID: id, workspaceURL: sidebar.project(ofChat: id)?.folderURL)
    }

    /// The terminal the open chat shows in `Details`; nil for the project.
    var selectedTerminalID: UUID? {
        get { terminals.selectedTerminalID(in: terminalScope) }
        set { terminals.selectTerminal(newValue, in: terminalScope) }
    }

    /// Runs `suggestion` at once in the open chat's folder, on the card over the composer.
    func runTerminalCommand(_ suggestion: TerminalCommandSuggestion) {
        let scope = terminalScope
        Task {
            await terminals.runCommand(suggestion, scope: scope, cwd: scope.workspaceURL)
        }
    }

    /// Opens a terminal of the open chat in `Details`.
    func openNewTerminal() {
        let scope = terminalScope
        guard let folder = scope.workspaceURL else {
            terminals.noteMissingFolder(in: scope)
            return
        }
        Task {
            await terminals.openNewTerminal(scope: scope, cwd: folder)
        }
    }

    /// Ends the terminals of a chat that is deleted. Going to another chat leaves them running.
    func cleanupTerminals(for threadID: UUID) {
        Task {
            await terminals.cleanup(threadID: threadID)
        }
    }
}
#endif
