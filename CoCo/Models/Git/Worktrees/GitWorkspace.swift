import Foundation

/// Snapshot of a resolved Git checkout's identity and HEAD state (`COCO-014`).
nonisolated struct GitWorkspace: Sendable, Equatable {
    let rootURL: URL
    let commonDirURL: URL
    let branchName: String?
    let headCommit: String?
    let isDetached: Bool
    let isUnborn: Bool
}
