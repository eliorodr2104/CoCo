import Foundation

/// What others wrote in a text lately: where each change is by now, and which of them lie one over the other.
///
/// An agent goes back to its own lines again and again. Each step can be taken back by itself for as long as nothing is
/// written over it, and then what was under it is where it was before. It has to hear of every edit to the text: of the
/// person's as each is made, and of the others' at once.
nonisolated struct HunkHistory: Sendable, Hashable {

    /// Enough for all that is in sight. The older ones are forgotten.
    private static let limit = 64

    /// How long a change can be taken back by itself, in seconds. There is no clock for it: it is looked at as others write
    /// the next time, so nothing goes from under the pointer while the person reads.
    private static let life: TimeInterval = 600

    /// In the order they came.
    private(set) var hunks: [EditorHunk] = []

    /// All of them from the first to the last in the text. Several places where lines were deleted can come to be one, and
    /// then nothing else tells which goes back before the other.
    private var order: [EditorHunk.ID] = []

    /// Those that no later one was written over.
    var topmost: [EditorHunk] {
        let hidden = Set(hunks.flatMap(\.hidden))
        return hidden.isEmpty ? hunks : hunks.filter { !hidden.contains($0.id) }
    }

    /// Takes in what others wrote, in the order it comes in the text, and has the older ones be where they are with that.
    /// Returns what is new. What the person chose over lines of their own is not offered to them again, and is all there is
    /// to say of its place.
    mutating func add(
        _ changes  : [(range: NSRange, before: String, after: String)],
        by provider: ModelProvider?,
        at date    : Date,
        isOffered  : Bool = true
    ) -> [EditorHunk] {
        hunks.removeAll { date.timeIntervalSince($0.appliedAt) >= Self.life }
        // None of the older ones is kept then. There may be thousands of changes.
        if changes.count >= Self.limit { hunks = [] }
        var new  : [EditorHunk] = []
        var delta = 0
        for (index, change) in changes.enumerated() {
            let length = (change.after as NSString).length
            defer { delta += length - change.range.length }
            guard index >= changes.count - Self.limit else { continue }

            let hunk = EditorHunk(
                id       : UUID(),
                provider : provider,
                range    : NSRange(location: change.range.location + delta, length: length),
                before   : change.before,
                after    : change.after,
                appliedAt: date,
                isOffered: isOffered,
                overlaps : hunks.reduce(into: [:]) { $0[$1.id] = $1.overlap(with: change.range) }
            )
            let after = Set(hunks.filter { $0.range.location >= change.range.upperBound }.map(\.id))
            order.insert(hunk.id, at: order.firstIndex(where: after.contains) ?? order.count)
            new.append(hunk)
        }
        let edits = changes.map { TextEdit(range: $0.range, text: $0.after) }
        for index in hunks.indices { hunks[index].range = hunks[index].range.moved(over: edits) }
        hunks = Array((hunks + new).suffix(Self.limit))
        forget(isOffered ? [] : hidden(by: Set(new.map(\.id))))
        return new
    }

    /// Follows an edit of the person's, and lets go of what is not there any more: it was deleted, or is as before again, as
    /// with ⌘Z. `text` has the edit already.
    mutating func follow(
        over edited: NSRange,
        by delta   : Int,
        in text    : NSString
    ) {
        guard !hunks.isEmpty else { return }

        let old     = NSRange(location: edited.location, length: edited.length - delta)
        let touched = topmost.filter { $0.range.meets(old) }.map(\.id)
        for index in hunks.indices { hunks[index].range = hunks[index].range.moved(over: edited, by: delta) }
        for id in touched.reversed() {
            guard let hunk = hunks.first(where: { $0.id == id }) else { continue }

            // What was deleted is back where it was.
            let place = hunk.after.isEmpty ? edited : hunk.range
            if place.length == (hunk.before as NSString).length, text.substring(with: place) == hunk.before {
                uncover(hunk, at: place.location)
            } else if hunk.range.length == 0, !hunk.after.isEmpty {
                keep(hunk)
            }
        }
    }

    /// Lets go of a change that is taken back, and has the others be where they are with that.
    mutating func undo(
        _ hunk    : EditorHunk,
        by inverse: HunkInverse
    ) {
        for index in hunks.indices { hunks[index].range = hunks[index].range.moved(over: inverse.edits) }
        guard !inverse.isWhole else { return uncover(hunk, at: inverse.place) }

        // The person changed something of it that stays: nobody can tell where the older ones are in that.
        forget(hidden(by: [hunk.id]).union(hunk.overlaps.keys).union(within(hunk)).union([hunk.id]))
    }

    /// Lets go of a change, and of all that is under it.
    mutating func keep(_ hunk: EditorHunk) {
        forget(hidden(by: [hunk.id]).union([hunk.id]))
    }

    /// Lets go of a change that is not there any more, and of what was changed within it since. What was there before begins
    /// at `place`, and the older ones are where they were in that.
    private mutating func uncover(
        _ hunk  : EditorHunk,
        at place: Int
    ) {
        forget(within(hunk))
        let old     = NSRange(location: place, length: (hunk.before as NSString).length)
        let earlier = Set(order.prefix { $0 != hunk.id })
        for index in hunks.indices {
            let range = hunks[index].range
            if let overlap = hunk.overlaps[hunks[index].id] {
                let start = overlap.start.map { place + $0 } ?? min(range.location, place)
                let end   = overlap.end.map { place + $0 } ?? max(range.upperBound, old.upperBound)
                hunks[index].range = NSRange(location: start, length: max(end - start, 0))
            } else if range.length == 0, earlier.contains(hunks[index].id) {
                hunks[index].range.location = min(range.location, place)
            }
        }
        // A later one that is over the same older one as well has only the rest of it: the end on this side is here.
        for later in hunks.indices.drop(while: { hunks[$0].id != hunk.id }).dropFirst() {
            for id in hunk.overlaps.keys {
                if earlier.contains(hunks[later].id) { hunks[later].overlaps[id]?.end = nil } else { hunks[later].overlaps[id]?.start = nil }
            }
        }
        forget([hunk.id])
        // One that was beside an older one may be within it, now that this has its end again.
        for older in topmost {
            for later in hunks.indices.drop(while: { hunks[$0].id != older.id }).dropFirst() where hunks[later].overlaps[older.id] == nil {
                let range = hunks[later].range
                guard older.range.location < range.location, range.upperBound < older.range.upperBound else { continue }

                hunks[later].overlaps[older.id] = EditorHunk.Overlap(start: nil, end: nil, isWider: true)
            }
        }
    }

    /// The later ones that changed only some of its lines.
    private func within(_ hunk: EditorHunk) -> Set<EditorHunk.ID> {
        Set(hunks.filter { $0.overlaps[hunk.id] != nil }.map(\.id))
    }

    /// All that is under some of them, however deep.
    private func hidden(by ids: Set<EditorHunk.ID>) -> Set<EditorHunk.ID> {
        hunks.reversed().reduce(into: []) { hidden, hunk in
            if ids.contains(hunk.id) || hidden.contains(hunk.id) { hidden.formUnion(hunk.hidden) }
        }
    }

    private mutating func forget(_ ids: Set<EditorHunk.ID>) {
        hunks.removeAll { ids.contains($0.id) }
        let known = Set(hunks.map(\.id))
        order.removeAll { !known.contains($0) }
    }
}
