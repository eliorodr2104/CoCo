import Foundation

/// Difference between two transcript projections: removals, insertions, changed rows, and
/// thinking bubbles replaced in place by incoming assistant replies.
nonisolated struct TranscriptUpdate: Sendable, Equatable {

    let removed: [Int]
    let inserted: [Int]
    let changed: [TranscriptItem.ID]
    let replaced: [Int]

    var isEmpty: Bool { removed.isEmpty && inserted.isEmpty && changed.isEmpty }

    init(from old: [TranscriptItem], to new: [TranscriptItem]) {
        let difference = new.map(\.id).difference(from: old.map(\.id))
        var removed: [Int] = []
        var inserted: [Int] = []
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.append(offset)
            case .insert(let offset, _, _): inserted.append(offset)
            }
        }
        removed.sort()
        inserted.sort()
        let replaced = Self.replacements(old, new, removed: &removed, inserted: &inserted)

        let previous = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let moved = Set(inserted.map { new[$0].id })
        let taken = Set(replaced.map { new[$0].id })
        self.removed = removed
        self.inserted = inserted
        self.replaced = replaced
        self.changed = new.compactMap { item in
            if taken.contains(item.id) { return item.id }
            guard !moved.contains(item.id), let before = previous[item.id], before != item else { return nil }
            return item.id
        }
    }

    private static func replacements(
        _ old: [TranscriptItem],
        _ new: [TranscriptItem],
        removed: inout [Int],
        inserted: inout [Int]
    ) -> [Int] {
        var replaced: [Int] = []
        for oldIndex in removed where old[oldIndex].kind == .thinking {
            let slot = oldIndex - removed.filter { $0 < oldIndex }.count
            guard let newIndex = inserted.first(where: { index in
                guard case .assistantReply = new[index].kind,
                      new[index].authorID == old[oldIndex].authorID else { return false }
                return index - inserted.filter { $0 < index }.count == slot
            }) else { continue }
            removed.removeAll { $0 == oldIndex }
            inserted.removeAll { $0 == newIndex }
            replaced.append(newIndex)
        }
        return replaced.sorted()
    }
}
