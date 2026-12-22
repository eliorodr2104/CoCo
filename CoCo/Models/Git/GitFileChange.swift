import Foundation

/// A single changed, untracked, or conflicted entry inside a Git comparison (`COCO-014`).
nonisolated struct GitFileChange: Sendable, Equatable, Identifiable {

    nonisolated enum Status: String, Sendable, Equatable, CaseIterable {
        case modified
        case added
        case deleted
        case renamed
        case untracked
        case conflicted

        var shortCode: String {
            switch self {
            case .modified:   "M"
            case .added:      "A"
            case .deleted:    "D"
            case .renamed:    "R"
            case .untracked:  "U"
            case .conflicted: "!"
            }
        }

        var label: String {
            switch self {
            case .modified:   "Modified"
            case .added:      "Added"
            case .deleted:    "Deleted"
            case .renamed:    "Renamed"
            case .untracked:  "Untracked"
            case .conflicted: "Conflicted"
            }
        }
    }

    let path: String
    let oldPath: String?
    let status: Status
    let additions: Int?
    let deletions: Int?
    let isBinary: Bool

    var id: String {
        if let oldPath {
            return "\(status.rawValue):\(oldPath)->\(path)"
        }
        return "\(status.rawValue):\(path)"
    }
}
