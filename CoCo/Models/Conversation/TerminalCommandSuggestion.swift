import Foundation

/// A suggested shell command displayed beneath an error row so users can copy it now or run it
/// directly inside an embedded terminal once connected.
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
