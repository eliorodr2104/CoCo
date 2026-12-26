import Foundation

/// Which chat a terminal belongs to, and in which checkout. A chat can have several terminals in one scope.
nonisolated struct TerminalScope: Sendable, Hashable {

    let threadID    : UUID
    let workspaceURL: URL?

    /// The same folder makes the same scope however its URL is written, with or without the slash at its end.
    init(
        threadID    : UUID,
        workspaceURL: URL? = nil
    ) {
        self.threadID     = threadID
        self.workspaceURL = workspaceURL.map {
            URL(filePath: $0.standardizedFileURL.path(percentEncoded: false), directoryHint: .isDirectory)
        }
    }
}
