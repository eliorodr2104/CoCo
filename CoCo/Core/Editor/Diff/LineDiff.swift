import Foundation

/// Which lines of a text took the place of which of another.
///
/// The shortest edit that does it, where that is cheap to find. In a longer stretch, the lines found once on both sides
/// hold the two together, in order, and what is between them is looked at the same way.
nonisolated enum LineDiff {

    struct Change: Sendable, Hashable {
        /// Empty for lines that were only added, before the line of that number.
        let old: Range<Int>
        /// Empty for lines that were only taken away.
        let new: Range<Int>

        var delta: Int { new.count - old.count }

        fileprivate func moved(by lines: Int) -> Change {
            Change(
                old: (old.lowerBound + lines)..<(old.upperBound + lines),
                new: (new.lowerBound + lines)..<(new.upperBound + lines)
            )
        }
    }

    // ponytail: the shortest edit costs the square of the lines that differ, so a longer stretch where no line is found
    // once is a single change. A linear-space Myers when that shows too much.
    private static let costlyLines = 1_000
    /// How many lines away a better place for a change is looked for.
    private static let reach = 100

    /// From the first to the last, with at least a line that is the same between each two.
    ///
    /// Lines that were only added, or only taken away, can often as well be the ones a little higher or lower: a new function
    /// without its `}`, but with the one over it. They are those a person would say, from where something begins.
    static func changes(
        from old: TextLines,
        to new  : TextLines
    ) -> [Change] {
        var changes = shortest(from: old, to: new)
        for (index, change) in changes.enumerated() where change.old.isEmpty || change.new.isEmpty {
            let side  = change.old.isEmpty ? \Change.new : \Change.old
            let text  = change.old.isEmpty ? new : old
            let lines = change[keyPath: side]
            let above = index == 0 ? lines.lowerBound : lines.lowerBound - changes[index - 1][keyPath: side].upperBound - 1
            let below = index == changes.count - 1 ? text.count - lines.upperBound : changes[index + 1][keyPath: side].lowerBound - lines.upperBound - 1
            let up    = (0..<min(above, reach)).prefix { text[lines.lowerBound - 1 - $0] == text[lines.upperBound - 1 - $0] }.count
            let down  = (0..<min(below, reach)).prefix { text[lines.lowerBound + $0] == text[lines.upperBound + $0] }.count

            func oddness(_ shift: Int) -> (Int, Int) {
                let start = seam(before: lines.lowerBound + shift, in: text)
                let end   = seam(before: lines.upperBound + shift, in: text)
                return (start.depth + end.depth, start.oddness + end.oddness)
            }
            // The lowest of those that are as good.
            if let best = (-up...down).reversed().min(by: { oddness($0) < oddness($1) }) { changes[index] = change.moved(by: best) }
        }
        return changes
    }

    /// How little something seems to begin right before a line: by how far in that stands, and then by what is over it.
    private static func seam(before line: Int, in text: TextLines) -> (depth: Int, oddness: Int) {
        let depth = (line..<min(line + reach, text.count)).lazy.compactMap(text.depth).first ?? 0
        guard line > 0, let above = text.depth(of: line - 1) else { return (depth, 0) }
        guard line < text.count, text.depth(of: line) != nil else { return (depth, 1) }

        return (depth, depth < above ? 3 : 2)
    }

    private static func shortest(
        from old: TextLines,
        to new  : TextLines
    ) -> [Change] {
        let shorter = min(old.count, new.count)
        var head    = 0
        while head < shorter, old[head] == new[head] { head += 1 }
        var tail = 0
        while tail < shorter - head, old[old.count - 1 - tail] == new[new.count - 1 - tail] { tail += 1 }

        let oldRest = head..<(old.count - tail)
        let newRest = head..<(new.count - tail)
        guard !oldRest.isEmpty, !newRest.isEmpty else {
            return oldRest.isEmpty && newRest.isEmpty ? [] : [Change(old: oldRest, new: newRest)]
        }

        // From here on a line is a number.
        var numbers: [TextLines.Line: Int] = [:]
        func number(_ line: TextLines.Line) -> Int {
            if let known = numbers[line] { return known }

            numbers[line] = numbers.count
            return numbers.count - 1
        }
        let a     = oldRest.map { number(old[$0]) }
        let b     = newRest.map { number(new[$0]) }
        let pairs = matches(a, b)

        var changes: [Change] = []
        var i = 0
        var j = 0
        for pair in pairs + [(a.count, b.count)] {
            if i < pair.0 || j < pair.1 {
                changes.append(Change(old: (head + i)..<(head + pair.0), new: (head + j)..<(head + pair.1)))
            }
            i = pair.0 + 1
            j = pair.1 + 1
        }
        return changes
    }

    /// The lines that stay, as places in `a` and in `b`, both going up.
    private static func matches(_ a: [Int], _ b: [Int]) -> [(Int, Int)] {
        var pairs  : [(Int, Int)] = []
        var pending: [(Range<Int>, Range<Int>)] = [(0..<a.count, 0..<b.count)]
        while var (x, y) = pending.popLast() {
            while let i = x.first, let j = y.first, a[i] == b[j] {
                pairs.append((i, j))
                x = (i + 1)..<x.upperBound
                y = (j + 1)..<y.upperBound
            }
            while let i = x.last, let j = y.last, a[i] == b[j] {
                pairs.append((i, j))
                x = x.lowerBound..<i
                y = y.lowerBound..<j
            }
            guard !x.isEmpty, !y.isEmpty else { continue }

            guard x.count + y.count > costlyLines else {
                pairs += shortestEdit(a, x, b, y)
                continue
            }
            let held = anchors(a, x, b, y)
            guard !held.isEmpty else { continue }

            var i = x.lowerBound
            var j = y.lowerBound
            for (p, q) in held {
                pairs.append((p, q))
                pending.append((i..<p, j..<q))
                i = p + 1
                j = q + 1
            }
            pending.append((i..<x.upperBound, j..<y.upperBound))
        }
        return pairs.sorted { $0.0 < $1.0 }
    }

    /// The most lines that are there once on each side and in the same order on both.
    private static func anchors(
        _ a: [Int],
        _ x: Range<Int>,
        _ b: [Int],
        _ y: Range<Int>
    ) -> [(Int, Int)] {
        // Where a line is on each side; -1 once it is there again.
        var places: [Int: (a: Int?, b: Int?)] = [:]
        for i in x { places[a[i], default: (nil, nil)].a = places[a[i]]?.a == nil ? i : -1 }
        for j in y where places[b[j]] != nil {
            places[b[j], default: (nil, nil)].b = places[b[j]]?.b == nil ? j : -1
        }
        let single = places.values
            .compactMap { place -> (Int, Int)? in
                guard let i = place.a, let j = place.b, i >= 0, j >= 0 else { return nil }

                return (i, j)
            }
            .sorted { $0.0 < $1.0 }

        // The longest run that goes up on `b` too: for each length, the pair it can end the lowest with.
        var ends     : [Int] = []
        var previous = [Int](repeating: -1, count: single.count)
        for (index, pair) in single.enumerated() {
            var low  = 0
            var high = ends.count
            while low < high {
                let middle = (low + high) / 2
                if single[ends[middle]].1 < pair.1 { low = middle + 1 } else { high = middle }
            }
            if low > 0 { previous[index] = ends[low - 1] }
            if low == ends.count { ends.append(index) } else { ends[low] = index }
        }
        var run: [(Int, Int)] = []
        var index = ends.last ?? -1
        while index >= 0 {
            run.append(single[index])
            index = previous[index]
        }
        return run.reversed()
    }

    private static func shortestEdit(
        _ a: [Int],
        _ x: Range<Int>,
        _ b: [Int],
        _ y: Range<Int>
    ) -> [(Int, Int)] {
        var goes  = Set<Int>()
        var comes = Set<Int>()
        for change in b[y].difference(from: a[x]) {
            switch change {
            case .remove(let offset, _, _): goes.insert(x.lowerBound + offset)
            case .insert(let offset, _, _): comes.insert(y.lowerBound + offset)
            }
        }
        return Array(zip(x.filter { !goes.contains($0) }, y.filter { !comes.contains($0) }))
    }
}
