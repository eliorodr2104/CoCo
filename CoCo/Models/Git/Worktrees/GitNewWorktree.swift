import Foundation

/// A worktree to make: a new branch, the commit it starts from, and the folder it is checked out in.
nonisolated struct GitNewWorktree: Sendable, Equatable {

    let branch: String
    /// A branch or a commit.
    let base  : String
    let folder: URL

    /// Beside the project's own folder and named after both, so that no checkout is inside another one.
    static func folder(for branch: String, beside checkout: URL) -> URL {
        let name = branch.map { $0.isLetter || $0.isNumber || "-_.".contains($0) ? $0 : "-" }
        return checkout.deletingLastPathComponent()
            .appending(path: "\(checkout.lastPathComponent)-\(String(name))", directoryHint: .isDirectory)
    }
}
