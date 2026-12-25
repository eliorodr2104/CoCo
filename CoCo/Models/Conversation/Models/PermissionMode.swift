import Foundation

/// How much an agent may do before it asks, by the agent's own name for it.
nonisolated struct PermissionMode: Sendable, Hashable, Codable, Identifiable {

    /// The longest line under a mode that the menu does not break in two.
    private static let summaryLimit = 48

    let id    : String
    let title : String
    /// One word for it, where the whole title is said elsewhere.
    var short : String?
    var detail: String?

    /// For beside the model, where there is little room: never more than two words.
    var compactTitle: String {
        short ?? title.split(separator: " ").prefix(2).joined(separator: " ")
    }

    /// `detail` on one line: an agent may describe a mode in a whole paragraph.
    var summary: String? {
        guard let line = detail?.split(whereSeparator: \.isNewline).first.map(String.init) else { return nil }

        let sentence = line.range(of: ". ").map { String(line[..<$0.lowerBound]) } ?? line
        guard sentence.count > Self.summaryLimit else { return sentence }

        let cut = sentence.prefix(Self.summaryLimit)
        return (cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut) + "…"
    }

    /// Guessed from the words of its name, since no agent gives one. A mode that asks for nothing is looked for first:
    /// “Don’t ask” must not get the hand of the modes that ask.
    var symbolName: String {
        let words = Self.words(of: id + " " + title.replacing("’", with: "").replacing("'", with: ""))
        func has(_ beginnings: String...) -> Bool {
            words.contains { word in beginnings.contains { word.hasPrefix($0) } }
        }
        return if has("bypass", "yolo", "never", "dont", "full", "unrestricted") {
            "exclamationmark.shield"
        } else if has("plan", "architect") {
            "list.bullet.indent"
        } else if has("untrusted", "strict") {
            "shield.lefthalf.filled"
        } else if has("read") {
            "eye"
        } else if has("edit", "code", "write") {
            "pencil.line"
        } else if has("ask", "default", "request", "manual") {
            "hand.raised"
        } else {
            "slider.horizontal.3"
        }
    }

    /// `acceptEdits` and `read-only` as their words, in lower case.
    private static func words(of name: String) -> [Substring] {
        name
            .replacing(/([a-z])([A-Z])/) { "\($0.1) \($0.2)" }
            .lowercased()
            .split { !$0.isLetter }
    }
}
