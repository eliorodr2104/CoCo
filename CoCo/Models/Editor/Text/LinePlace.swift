import Foundation

/// A line a person wrote down, and a column in it if there is one: `42`, or `42:7`. Both are counted from 1.
nonisolated struct LinePlace: Sendable, Hashable {

    let line  : Int
    let column: Int?

    /// Nil for what is no such place. A colon with nothing after it yet is one.
    init?(_ words: String) {
        let parts = words.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 2, let line = Int(parts[0]), line > 0 else { return nil }

        self.line = line
        guard parts.count == 2, !parts[1].isEmpty else {
            column = nil
            return
        }
        guard let column = Int(parts[1]), column > 0 else { return nil }

        self.column = column
    }
}
