/// A file or a folder of a project, as its folder lists it.
nonisolated struct FileTreeNode: Sendable, Hashable, Identifiable {

    /// Where it is seen in the project. What it leads to, as a link, is only looked at when it is opened.
    let path    : String
    let name    : String
    let isFolder: Bool
    /// Named to be left out, or known to be of no interest to a person.
    let isHidden: Bool

    var id: String { path }
}
