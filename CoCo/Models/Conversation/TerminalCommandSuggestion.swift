import Foundation

/// A command shown beneath an error, to be copied or run in a terminal of the chat it is in. It is run as it is written:
/// whatever it has that CoCo did not write itself goes through `ShellWords` first.
nonisolated struct TerminalCommandSuggestion: Sendable, Hashable, Identifiable {

    let id     : String
    let label  : String
    let command: String
    let note   : String?

    init(
        id     : String? = nil,
        label  : String,
        command: String,
        note   : String? = nil
    ) {
        self.id      = id ?? command
        self.label   = label
        self.command = command
        self.note    = note
    }
}
