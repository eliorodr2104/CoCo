import Foundation

/// The lines of a file that something is said of.
nonisolated struct CodeAnchor: Codable, Sendable, Hashable {

    /// Where the file is in its project.
    let path      : String
    /// The first and the last of them, counted from 1.
    let lines     : ClosedRange<Int>
    /// Of all the text they are in (SHA-256): where that is another, they may be elsewhere.
    let baseHash  : String
    /// Most of what they said when this was written is gone.
    var isOutdated = false

    /// The file and the folder it is in, for where there is little room.
    var shortPath: String { path.split(separator: "/").suffix(2).joined(separator: "/") }

    var name: String { (path as NSString).lastPathComponent }

    var fileExtension: String { (path as NSString).pathExtension }

    /// The lines alone, as in `12–14`.
    var span: String {
        lines.count == 1 ? "\(lines.lowerBound)" : "\(lines.lowerBound)–\(lines.upperBound)"
    }

    /// The lines as they are read, as in `lines 12-14`.
    var words: String {
        lines.count == 1 ? "line \(lines.lowerBound)" : "lines \(lines.lowerBound)-\(lines.upperBound)"
    }
}
