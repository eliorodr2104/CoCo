import Foundation

nonisolated extension [NSRange] {

    /// From the first to the last, and one for those that overlap. A caret at either end of another is part of it.
    var merged: [NSRange] {
        sorted { $0.location < $1.location }.reduce(into: []) { apart, range in
            guard let last = apart.last,
                  range.location < last.upperBound || range.location == last.upperBound && (range.length == 0 || last.length == 0)
            else { return apart.append(range) }

            apart[apart.count - 1] = last.union(range)
        }
    }
}
