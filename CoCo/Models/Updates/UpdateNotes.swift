import Foundation

/// The highlights a release has in the feed: plain text, one a line, as `packaging/updates/<version>.txt` has them.
nonisolated enum UpdateNotes {

    static func lines(of text: String?) -> [String] {
        (text ?? "")
            .split(whereSeparator: \.isNewline)
            .map { line in
                let words = line.trimmingCharacters(in: .whitespaces)
                return words.hasPrefix("- ") ? String(words.dropFirst(2)) : words
            }
            .filter { !$0.isEmpty }
    }

    /// `Live Plan: steps light up` as its name and what is said of it.
    static func parts(of line: String) -> (name: String, detail: String?) {
        guard let colon = line.range(of: ": ") else { return (line, nil) }

        // On a line of its own in the card, so it begins as a sentence.
        let detail = line[colon.upperBound...]
        return (String(line[..<colon.lowerBound]), detail.prefix(1).uppercased() + detail.dropFirst())
    }
}
