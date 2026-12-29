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
    /// Whether it came by itself, and can be taken back by itself. What the person chose over their own lines is not
    /// offered to them again.
    var isOffered = true
    /// The older changes it wrote over, and how they lay there: they are to be just so again once it is taken back.
    var overlaps: [UUID: Overlap] = [:]

    /// How a change lay to lines that a later one took the place of.
    struct Overlap: Sendable, Hashable {
        /// Where it began and ended, counted from the first character of those lines. Nil for an end that was not there.
        var start: Int?
        var end  : Int?
        /// It had more lines than those, and still has. Otherwise there is nothing of its own any more, and it waits until the
        /// later one is taken back.
        let isWider: Bool
    }

    /// How many lines there are now, or were where there are none.
    var lineCount: Int { TextLines(after.isEmpty ? before : after).count }

    /// Those there is nothing left of under this one.
    var hidden: [UUID] { overlaps.filter { !$1.isWider }.map(\.key) }

    /// How this one lies to `lines`, which another is about to take the place of. Nil where it is only beside them.
    func overlap(with lines: NSRange) -> Overlap? {
        let start = range.location - lines.location
        let end   = start + range.length
        guard start < lines.length, end > 0 else { return nil }

        return Overlap(
            start  : start >= 0 ? start : nil,
            end    : end <= lines.length ? end : nil,
            isWider: start <= 0 && end >= lines.length && range.length > lines.length
        )
    }
}
