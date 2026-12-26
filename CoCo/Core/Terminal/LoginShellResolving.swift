import Foundation

/// Finds the shell a terminal runs.
nonisolated protocol LoginShellResolving: Sendable {

    /// `override` when it can be run, or else the person's own shell.
    func resolve(override: URL?) -> LoginShell
}
