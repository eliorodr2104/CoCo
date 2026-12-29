import Foundation

/// Changed files that are listed together: those of one folder, or all of them when folders would only be in the way.
nonisolated struct GitChangeGroup: Sendable, Equatable, Identifiable {

    /// Nil for the files that are not under a folder's name.
    let folder: String?
    let files : [GitFileChange]

    var id: String { folder ?? "" }

    var additions: Int { files.reduce(0) { $0 + ($1.additions ?? 0) } }
    var deletions: Int { files.reduce(0) { $0 + ($1.deletions ?? 0) } }

    /// By folder only where that says something: there is more than one, and one of them has more than a file.
    static func groups(of changes: [GitFileChange]) -> [GitChangeGroup] {
        let folders = Dictionary(grouping: changes, by: \.folder)
        guard folders.count > 1, folders.contains(where: { $0.key != "" && $0.value.count > 1 }) else {
            return changes.isEmpty ? [] : [GitChangeGroup(folder: nil, files: changes)]
        }
        // The project's own files first, as they have no name above them.
        return folders.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { folder in
            GitChangeGroup(folder: folder.isEmpty ? nil : folder, files: folders[folder] ?? [])
        }
    }
}
