import Foundation

/// What takes back the lines somebody else wrote, and nothing else: the merge that brought them in, the other way around.
///
/// The person's own changes to other lines among them stay. Where both changed the same ones, they are as before again.
nonisolated struct HunkInverse: Sendable, Hashable {

    /// In the order they come in the text, none over another. There are none where the text is as before already.
    let edits: [TextEdit]

    /// Where what was there before begins once they are made.
    let place: Int

    /// Whether it is all there then, and nothing else.
    let isWhole: Bool

    init(
        of hunk: EditorHunk,
        in text: String
    ) {
        let text = text as NSString
        guard hunk.range.upperBound <= text.length else {
            (edits, place, isWhole) = ([], hunk.range.location, false)
            return
        }

        // Something may have been typed on the lines beside its first and last character. Lines that were deleted go back
        // before the one that took their place, whole, or after the last one.
        let lines  = text.lineRange(for: hunk.range)
        let isLast = hunk.after.isEmpty && hunk.range.location == text.length && lines.length > 0
        let own    = hunk.after.isEmpty && !isLast ? NSRange(location: lines.location, length: 0) : hunk.range
        let head   = text.substring(with: NSRange(location: lines.location, length: own.location - lines.location))
        let tail   = text.substring(with: NSRange(location: own.upperBound, length: lines.upperBound - own.upperBound))
        // The last line of a file may have had no break, and there may be others under it now.
        let isJoined = !hunk.before.isEmpty && !Self.isEnded(hunk.before) && Self.isEnded(hunk.after)
            && own.upperBound < text.length
        let local    = text.substring(with: lines)
        let external = head + (isLast ? "\n" : "") + hunk.before + (isJoined ? "\n" : "") + tail
        let merge    = LineMerge(base: head + hunk.after + tail, local: local, external: external)
        let taken    = (merge.hunks.map { TextEdit(range: $0.localRange, text: $0.after) }
            + merge.conflicts.map { TextEdit(range: $0.localRange, text: $0.external) })
            .sorted { $0.range.location < $1.range.location }
        let result   = NSMutableString(string: local)
        for edit in taken.reversed() { result.replaceCharacters(in: edit.range, with: edit.text) }
        edits   = taken.map { TextEdit(range: NSRange(location: $0.range.location + lines.location, length: $0.range.length), text: $0.text) }
        place   = own.location + (isLast ? 1 : 0)
        isWhole = result.isEqual(to: external)
    }

    /// Whether something could be put after it as a line of its own.
    private static func isEnded(_ text: String) -> Bool {
        text.last?.isNewline ?? true
    }
}
