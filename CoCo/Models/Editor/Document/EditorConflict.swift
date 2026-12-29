import Foundation

/// Lines that were changed in the editor and on disk, each its own way.
nonisolated struct EditorConflict: Sendable, Hashable, Identifiable {

    enum Side: Sendable, Hashable {
        case local
        case external
    }

    /// It stays the same one for as long as it is over the same lines with the same ones on disk.
    let id       : UUID
    /// The agent that was at work in the project as it came up; nil when none was.
    let provider : ModelProvider?
    /// The editor's lines, wherever they are by now.
    var range    : NSRange
    /// Where they are in the text both sides are told from, as they were before either changed them.
    var baseRange: NSRange
    let common   : String
    let local    : String
    let external : String

    init(
        _ conflict: LineMerge.Conflict,
        id        : UUID,
        provider  : ModelProvider?
    ) {
        self.id       = id
        self.provider = provider
        range     = conflict.mergedRange
        baseRange = conflict.baseRange
        common    = conflict.common
        local     = conflict.local
        external  = conflict.external
    }

    /// Wherever they are in the file, and whatever was typed since.
    func isSame(as other: LineMerge.Conflict) -> Bool {
        common == other.common && external == other.external
    }
}
