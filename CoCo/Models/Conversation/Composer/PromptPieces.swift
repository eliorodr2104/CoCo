import Foundation

/// Pieces of the chat inside what the person writes: each stands in the text as one character, `mark`, and the
/// first mark is the first piece.
///
/// They are pieces only while the message is written. Once it goes they are text like the rest, in the very
/// place they had: code between backticks or in a fence, words between quotation marks or after `>`.
nonisolated enum PromptPieces {

    static let mark: Character = "\u{FFFC}"

    /// `text` with each of its marks replaced by its piece. A mark with no piece left is dropped.
    static func written(
        _ text     : String,
        with pieces: [MessageQuote]
    ) -> String {
        guard text.contains(mark) else { return text }

        var result = ""
        var left   = pieces[...]
        var isAfterBlock = false
        for character in text {
            guard character == mark else {
                // A fence is a line of its own.
                if isAfterBlock, character != "\n" { result += "\n" }
                isAfterBlock = false
                result.append(character)
                continue
            }
            guard let piece = left.popFirst() else { continue }

            if isAfterBlock { result += "\n" }
            if isInline(piece) {
                result      += inline(piece)
                isAfterBlock = false
            } else {
                if !result.isEmpty, result.last != "\n" { result += "\n" }
                result      += block(piece)
                isAfterBlock = true
            }
        }
        return result
    }

    /// Whether a piece reads as a word of the sentence it is in, rather than as a block of its own.
    static func isInline(_ piece: MessageQuote) -> Bool {
        piece.text.count <= 80 && !piece.text.contains("\n")
    }

    private static func inline(_ piece: MessageQuote) -> String {
        guard piece.kind != .excerpt else { return "“\(piece.text)”" }

        // As in Markdown: more backticks around than there are inside.
        let ticks = fence(for: piece.text, atLeast: 1)
        let room  = piece.text.contains("`") ? " " : ""
        return ticks + room + piece.text + room + ticks
    }

    private static func block(_ piece: MessageQuote) -> String {
        guard piece.kind != .excerpt else {
            return piece.text.split(separator: "\n", omittingEmptySubsequences: false).map { "> \($0)" }.joined(separator: "\n")
        }

        let ticks = fence(for: piece.text, atLeast: 3)
        let info  = switch piece.kind {
        case .code(let language, let file): [language ?? (file == nil ? nil : "text"), file].compactMap(\.self).joined(separator: " ")
        case .command:                      "sh"
        default:                            ""
        }
        return "\(ticks)\(info)\n\(piece.text)\n\(ticks)"
    }

    private static func fence(for text: String, atLeast count: Int) -> String {
        let longest = text.matches(of: /`+/).map(\.output.count).max() ?? 0
        return String(repeating: "`", count: max(count, longest + 1))
    }
}
