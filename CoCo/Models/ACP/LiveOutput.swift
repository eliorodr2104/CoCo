import Foundation

/// The end of what a command printed so far. A command can print without end, so the start of it is let go.
nonisolated struct LiveOutput: Sendable, Hashable {

    /// The most bytes shown while a command runs. What it printed is told whole once it is over.
    static let limit = 4_000

    private var text = ""

    /// All that is shown of it.
    var tail: String { Self.tail(of: text) }

    mutating func append(_ piece: String) {
        text += piece
        // Not at every piece, as each cut copies what is left.
        if text.utf8.count > 4 * Self.limit { text = Self.end(of: text) }
    }

    /// The last lines of `output` as a terminal would leave them: of a line written over itself, only its last state.
    static func tail(of output: String) -> String {
        end(of: output)
            .replacing(/\u{1B}\[[0-9;?]*[ -\/]*[@-~]/, with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.split(separator: "\r").last ?? "" }
            .joined(separator: "\n")
    }

    private static func end(of text: String) -> String {
        guard text.utf8.count > limit else { return text }

        let end = String(decoding: text.utf8.suffix(limit), as: UTF8.self)
        // From the first whole line, if it has any.
        return end.firstIndex(of: "\n").map { String(end[end.index(after: $0)...]) } ?? end
    }
}
