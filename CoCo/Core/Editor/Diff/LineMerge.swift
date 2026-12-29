import Foundation

/// Two texts that both came from a third, brought together line by line.
///
/// What only one side changed is taken from it. Where both changed the same lines, each its own way, nobody is written
/// over: the text keeps the local ones, and the other side's are told as a conflict.
nonisolated struct LineMerge: Sendable, Hashable {

    /// A change of the other side that the local text took.
    struct Hunk: Sendable, Hashable {
        /// The lines it took the place of, in the local text.
        let localLines : Range<Int>
        /// Where it is in the merged text.
        let mergedLines: Range<Int>
        /// The characters it took the place of, in the local text.
        let localRange : NSRange
        /// Where its characters are in the merged text.
        let mergedRange: NSRange
        let before     : String
        let after      : String

        /// How far it moved every line under it.
        var lineDelta: Int { mergedLines.count - localLines.count }
    }

    /// Lines both sides changed. The merged text has the local ones.
    struct Conflict: Sendable, Hashable {
        /// The characters of `local`, in the local text.
        let localRange : NSRange
        let mergedLines: Range<Int>
        let mergedRange: NSRange
        /// Where `common` is in the merge's `base`.
        let baseRange  : NSRange
        let common     : String
        let local      : String
        let external   : String
    }

    /// The two together, with the local side of each conflict.
    let text: String

    /// What both sides have in common now: the external text, but for the lines of a conflict, which are as they were
    /// before either side changed them. Merging from here again says the same.
    let base: String

    /// In the order they come in the text, none over another.
    let hunks: [Hunk]

    let conflicts: [Conflict]

    init(
        base    : String,
        local   : String,
        external: String
    ) {
        let common = TextLines(base)
        let mine   = TextLines(local)
        let theirs = TextLines(external)

        var text       : [UInt16] = []
        var kept       : [UInt16] = []
        var hunks      : [Hunk] = []
        var conflicts  : [Conflict] = []
        // How far the lines of each side are written already.
        var minePlace  = 0
        var theirPlace = 0
        var delta      = 0
        text.reserveCapacity(max(mine.units.count, theirs.units.count))
        kept.reserveCapacity(theirs.units.count)

        for meeting in Self.meetings(common, mine, theirs) {
            let isSame = mine.isSame(meeting.mine, as: theirs, meeting.theirs)

            text += mine.slice(minePlace..<meeting.mine.lowerBound)
            minePlace = meeting.mine.upperBound
            let start     = text.count
            let firstLine = meeting.mine.lowerBound + delta
            if meeting.isExternal, !meeting.isShared, !isSame {
                text += theirs.slice(meeting.theirs)
                hunks.append(
                    Hunk(
                        localLines : meeting.mine,
                        mergedLines: firstLine..<(firstLine + meeting.theirs.count),
                        localRange : NSRange(mine.offsets(of: meeting.mine)),
                        mergedRange: NSRange(start..<text.count),
                        before     : mine.text(of: meeting.mine),
                        after      : theirs.text(of: meeting.theirs)
                    )
                )
                delta += meeting.theirs.count - meeting.mine.count
            } else {
                text += mine.slice(meeting.mine)
            }

            guard meeting.isShared, !isSame else { continue }

            kept += theirs.slice(theirPlace..<meeting.theirs.lowerBound)
            let keptStart = kept.count
            kept += common.slice(meeting.common)
            theirPlace = meeting.theirs.upperBound
            conflicts.append(
                Conflict(
                    localRange : NSRange(mine.offsets(of: meeting.mine)),
                    mergedLines: firstLine..<(firstLine + meeting.mine.count),
                    mergedRange: NSRange(start..<text.count),
                    baseRange  : NSRange(keptStart..<kept.count),
                    common     : common.text(of: meeting.common),
                    local      : mine.text(of: meeting.mine),
                    external   : theirs.text(of: meeting.theirs)
                )
            )
        }
        text += mine.slice(minePlace..<mine.count)
        kept += theirs.slice(theirPlace..<theirs.count)

        self.text      = hunks.isEmpty ? local : String(decoding: text, as: UTF16.self)
        self.base      = conflicts.isEmpty ? external : String(decoding: kept, as: UTF16.self)
        self.hunks     = hunks
        self.conflicts = conflicts
    }

    /// A stretch of the common text that a side changed, or both, and what each has there.
    private struct Meeting {
        let common    : Range<Int>
        let mine      : Range<Int>
        let theirs    : Range<Int>
        /// Both sides changed it.
        let isShared  : Bool
        /// The other side changed it.
        let isExternal: Bool
    }

    /// The changes of both sides from the first line to the last, those over the same lines as one.
    private static func meetings(
        _ common: TextLines,
        _ mine  : TextLines,
        _ theirs: TextLines
    ) -> [Meeting] {
        let left  = LineDiff.changes(from: common, to: mine)
        let right = LineDiff.changes(from: common, to: theirs)

        /// Lines that are next to each other are not the same lines, nor are those put right before or after them. Under
        /// a last line that has no break nothing can be put as it is.
        func meet(_ a: LineDiff.Change, _ b: LineDiff.Change) -> Bool {
            switch (a.old.isEmpty, b.old.isEmpty) {
            case (true, true)  : a.old.lowerBound == b.old.lowerBound
            case (false, false): a.old.overlaps(b.old)
            case (true, false) : isInside(a.old.lowerBound, b, of: theirs)
            case (false, true) : isInside(b.old.lowerBound, a, of: mine)
            }
        }
        func isInside(_ place: Int, _ change: LineDiff.Change, of side: TextLines) -> Bool {
            let isOpenEnded = side.isOpenEnded && !change.new.isEmpty && change.new.upperBound == side.count
            return change.old.lowerBound < place
                && (place < change.old.upperBound || isOpenEnded && place == change.old.upperBound)
        }

        var meetings   : [Meeting] = []
        var i          = 0
        var j          = 0
        // How many lines each side has by now that the common text has not.
        var leftDelta  = 0
        var rightDelta = 0
        while i < left.count || j < right.count {
            let firstLeft  = i
            let firstRight = j
            let startsLeft = j == right.count || i < left.count
                && (left[i].old.lowerBound, left[i].old.upperBound) <= (right[j].old.lowerBound, right[j].old.upperBound)
            if startsLeft { i += 1 } else { j += 1 }

            var isGrowing = true
            while isGrowing {
                isGrowing = false
                if i > firstLeft, j < right.count, meet(left[i - 1], right[j]) {
                    j += 1
                    isGrowing = true
                }
                if j > firstRight, i < left.count, meet(left[i], right[j - 1]) {
                    i += 1
                    isGrowing = true
                }
            }

            let ours        = left[firstLeft..<i]
            let others      = right[firstRight..<j]
            let ranges      = ours.map(\.old) + others.map(\.old)
            let start       = ranges.map(\.lowerBound).min() ?? 0
            let end         = ranges.map(\.upperBound).max() ?? start
            let leftGrowth  = ours.reduce(0) { $0 + $1.delta }
            let rightGrowth = others.reduce(0) { $0 + $1.delta }
            meetings.append(
                Meeting(
                    common    : start..<end,
                    mine      : (start + leftDelta)..<(end + leftDelta + leftGrowth),
                    theirs    : (start + rightDelta)..<(end + rightDelta + rightGrowth),
                    isShared  : !ours.isEmpty && !others.isEmpty,
                    isExternal: !others.isEmpty
                )
            )
            leftDelta  += leftGrowth
            rightDelta += rightGrowth

            // Where no side has more lines or fewer, each line has its own on both others, and only those both changed meet.
            if let last = meetings.last, last.isShared, (ours + others).allSatisfy({ $0.delta == 0 }) {
                meetings.removeLast()
                meetings += Self.lineByLine(last, common, mine, theirs)
            }
        }
        return meetings
    }

    /// The parts of a stretch that only one side changed, and those both did.
    private static func lineByLine(
        _ meeting: Meeting,
        _ common : TextLines,
        _ mine   : TextLines,
        _ theirs : TextLines
    ) -> [Meeting] {
        enum Kind { case same, onlyMine, onlyTheirs, both }

        func kind(_ index: Int) -> Kind {
            let old = common[meeting.common.lowerBound + index]
            let own = mine[meeting.mine.lowerBound + index]
            let new = theirs[meeting.theirs.lowerBound + index]
            if own == new { return .same }
            if own == old { return .onlyTheirs }
            return new == old ? .onlyMine : .both
        }

        var parts: [Meeting] = []
        var start = 0
        while start < meeting.common.count {
            let first = kind(start)
            var end   = start + 1
            while end < meeting.common.count, kind(end) == first { end += 1 }
            parts.append(
                Meeting(
                    common    : (meeting.common.lowerBound + start)..<(meeting.common.lowerBound + end),
                    mine      : (meeting.mine.lowerBound + start)..<(meeting.mine.lowerBound + end),
                    theirs    : (meeting.theirs.lowerBound + start)..<(meeting.theirs.lowerBound + end),
                    isShared  : first == .same || first == .both,
                    isExternal: first != .onlyMine
                )
            )
            start = end
        }
        return parts
    }
}
