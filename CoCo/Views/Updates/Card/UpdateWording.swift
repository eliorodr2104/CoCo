import Foundation

/// The same words for the update wherever it is told of.
nonisolated enum UpdateWording {

    static func size(_ bytes: Int64) -> String {
        bytes.formatted(.byteCount(style: .file, spellsOutZero: false))
    }

    static func percent(_ progress: Double) -> String {
        // Down, so that it is at 100 only when it is.
        "\(Int((progress * 100).rounded(.down)))%"
    }

    /// `5.9 / 9.4 MB`, with both units only where they are not the same.
    static func received(_ received: Int64, of total: Int64?) -> String {
        guard let total else { return size(received) }

        let whole = size(total)
        let part  = size(min(received, total))
        let units = [part, whole].map { $0.split(whereSeparator: \.isWhitespace) }
        guard units.allSatisfy({ $0.count == 2 }), received <= 0 || units[0][1] == units[1][1] else {
            return "\(part) / \(whole)"
        }
        return "\(units[0][0]) / \(whole)"
    }

    static func speed(_ bytesPerSecond: Int64) -> String {
        "\(size(bytesPerSecond))/s"
    }

    /// `new` cut where it stops being `old`: from the first number that is not the same.
    static func change(from old: String, to new: String) -> (same: String, changed: String) {
        let before = old.split(separator: ".", omittingEmptySubsequences: false)
        let after  = new.split(separator: ".", omittingEmptySubsequences: false)
        let same   = zip(before, after).prefix { $0 == $1 }.count
        guard same > 0, same < after.count else { return same == 0 ? ("", new) : (new, "") }

        return (after[..<same].joined(separator: ".") + ".", after[same...].joined(separator: "."))
    }
}
