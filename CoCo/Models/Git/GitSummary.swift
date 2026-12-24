import Foundation

/// A checkout in a few words: where it is and how much is not committed.
nonisolated struct GitSummary: Sendable, Hashable {

    /// The branch, or the short commit of a detached checkout.
    let branch   : String
    /// How many files are not as they were committed, new ones too.
    let files    : Int
    let additions: Int
    let deletions: Int

    /// Something is not committed, though it may add no line to count: a new file, a picture.
    var isDirty    : Bool { files > 0 }
    var countsLines: Bool { additions + deletions > 0 }
}
