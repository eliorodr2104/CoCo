/// A line of the tree of files, with what is drawn before its name.
nonisolated struct FileTreeRow: Sendable, Hashable, Identifiable {

    let node: FileTreeNode

    /// For each folder it is in, from the outermost: whether something of that folder comes under this row, which the
    /// line of the folder goes on to.
    let trunks: [Bool]

    let isExpanded: Bool

    var id: String { node.path }
    var depth: Int { trunks.count }
}
