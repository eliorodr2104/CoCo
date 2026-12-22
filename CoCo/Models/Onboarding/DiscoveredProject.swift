import Foundation

/// A local workspace discovered by the opt-in project scanner (`Find my projects`), enriched with
/// safe git remote metadata and Claude Code / Codex session counts.
nonisolated struct DiscoveredProject: Sendable, Hashable, Identifiable {

    enum Source: String, Sendable, Hashable {
        case claudeCode
        case codex
        case developerFolder

        var badgeTitle: String? {
            switch self {
            case .claudeCode:      "Claude Code"
            case .codex:           "Codex"
            case .developerFolder: nil
            }
        }
    }

    let url                : URL
    let name               : String
    let gitRemote          : String?
    let source             : Source
    let recentSessionCount : Int
    let recentSessionTitles: [String]

    var id: String { url.standardizedFileURL.path }
}
