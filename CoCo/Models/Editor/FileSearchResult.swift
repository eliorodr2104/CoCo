/// A file that was searched for, and the folder it is in, from the project's own.
nonisolated struct FileSearchResult: Sendable, Hashable, Identifiable {

    let node  : FileTreeNode
    /// Empty at the top of the project.
    let folder: String

    var id: String { node.path }
}
