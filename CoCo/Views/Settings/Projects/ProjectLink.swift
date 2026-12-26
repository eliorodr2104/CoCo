#if os(macOS)
import SwiftUI

/// Whether a project's folder is still where it was linked, as a sign, a colour and a word.
nonisolated enum ProjectLink: Equatable, Sendable {

    /// Not looked for yet.
    case checking(URL)
    case linked(URL, remote: String?)
    case missing(URL)
    case notFolder(URL)
    case unlinked

    /// Reads the disk: not for the main thread.
    static func read(_ folder: URL) -> ProjectLink {
        switch WorkspaceStatus.evaluate(folder) {
        case .available:    .linked(folder, remote: LocalSessionImportService.readSanitizedGitRemote(for: folder))
        case .missing:      .missing(folder)
        case .notDirectory: .notFolder(folder)
        case nil:           .unlinked
        }
    }

    var title: String {
        switch self {
        case .checking:  "Checking folder"
        case .linked:    "Linked"
        case .missing:   "Folder not found"
        case .notFolder: "Not a folder"
        case .unlinked:  "No folder linked"
        }
    }

    var symbol: String {
        switch self {
        case .checking:            "link.circle"
        case .linked:              "link.circle.fill"
        case .missing, .notFolder: "exclamationmark.triangle.fill"
        case .unlinked:            "questionmark.circle"
        }
    }

    /// Nil when there is nothing to be told of it.
    var color: Color? {
        switch self {
        case .linked:              .green
        case .missing, .notFolder: .orange
        case .checking, .unlinked: nil
        }
    }

    /// How it stands, then the whole path and the remote, for the tooltip and VoiceOver.
    var details: [String] {
        switch self {
        case .linked(let folder, let remote):
            [title, folder.path(percentEncoded: false), remote].compactMap(\.self)
        case .checking(let folder), .missing(let folder), .notFolder(let folder):
            [title, folder.path(percentEncoded: false)]
        case .unlinked:
            [title]
        }
    }
}
#endif
