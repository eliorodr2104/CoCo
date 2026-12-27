import Foundation

/// Lines somebody else wrote in a file that is open: an agent, or another app.
nonisolated struct EditorHunk: Sendable, Hashable, Identifiable {

    let id: UUID
    /// The agent that was at work in the project then; nil when none was.
    let provider : ModelProvider?
    /// Its characters, wherever they are by now. It moves as the text before it is edited.
    var range    : NSRange
    let before   : String
    let after    : String
    let appliedAt: Date
}
