import Foundation

/// Tells which words of an answer are about which comment, while they come.
///
/// A comment that was sent alone has all of the answer. Of several, each has what follows its mark (`CommentMark`) at the
/// start of a line, up to the next one. What the agent says before the first mark of a message is about none of them, and
/// where it uses no mark at all nobody can tell: the answer is in the chat, whole, either way.
nonisolated struct CommentReplies: Sendable {

    /// A comment, and the first message of the answer that can be about it: it may have joined a turn under way.
    private struct Listener {
        let id   : UUID
        let mark : String?
        let start: Int
    }

    private struct Message {
        let id  : UUID
        var lead: String
        var said: [UUID: String]
    }

    private var listeners: [Listener] = []
    private var messages : [Message]  = []

    /// Has the comments of a message hear the answer from now on.
    mutating func listen(for quotes: [MessageQuote]) {
        let marks = CommentMark.marks(of: quotes)
        listeners += quotes.filter { $0.anchor != nil }.map { Listener(id: $0.id, mark: marks[$0.id], start: messages.count) }
    }

    var ids: [UUID] { listeners.map(\.id) }

    /// Takes in all that a message of the answer says so far. As long as it `goesOn`, its last line may be half a mark.
    mutating func hear(
        _ text    : String,
        in message: UUID,
        goesOn    : Bool
    ) {
        // Who joins later is only told which there were.
        let text  = listeners.isEmpty ? "" : text
        let marks = Dictionary(listeners.compactMap { one in one.mark.map { ($0, one.id) } }, uniquingKeysWith: { $1 })
        // ponytail: a message is read from its start each time some of it comes, which takes 1.4 ms for one of 30 KB in a debug
        // build. Go on from the last mark if answers get much longer than that.
        let (lead, said) = Self.parts(of: text, marks: marks, goesOn: goesOn)
        if let index = messages.lastIndex(where: { $0.id == message }) {
            messages[index].lead = lead
            messages[index].said = said
        } else {
            messages.append(Message(id: message, lead: lead, said: said))
        }
    }

    /// What was said about a comment so far, or nil for nothing yet.
    func reply(to id: UUID) -> String? {
        guard let listener = listeners.last(where: { $0.id == id }) else { return nil }

        let heard = messages.dropFirst(listener.start).compactMap { listener.mark == nil ? $0.lead : $0.said[id] }.filter { !$0.isEmpty }
        return heard.isEmpty ? nil : heard.joined(separator: "\n\n")
    }

    /// The message that first says something about it.
    func message(for id: UUID) -> UUID? {
        guard let listener = listeners.last(where: { $0.id == id }) else { return nil }

        return messages.dropFirst(listener.start).first { listener.mark == nil ? !$0.lead.isEmpty : $0.said[id] != nil }?.id
    }

    // MARK: Reading a message

    /// Cuts a message at the marks: what is before the first, and what each comment is told.
    static func parts(
        of text: String,
        marks  : [String: UUID],
        goesOn : Bool = false
    ) -> (lead: String, said: [UUID: String]) {
        guard !marks.isEmpty else { return (text.trimmingCharacters(in: .whitespacesAndNewlines), [:]) }

        var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        if goesOn, let last = lines.last, isHalfMark(last) { lines.removeLast() }

        var lead : [Substring] = []
        var said : [UUID: [Substring]] = [:]
        var about: [UUID] = []
        var isInCode = false
        for line in lines {
            var line = line
            if !isInCode, let (ids, rest) = opening(of: line, marks: marks) {
                about = ids
                line  = rest
                // It may come back to one.
                for id in ids where said[id] != nil { said[id]?.append("") }
            }
            if line.drop(while: { $0 == " " }).hasPrefix("```") { isInCode.toggle() }
            if about.isEmpty { lead.append(line) }
            for id in about { said[id, default: []].append(line) }
        }
        return (trimmed(lead), said.mapValues(trimmed))
    }

    /// What may stand before a mark on its line: a list, a heading, a quotation, bold words or code.
    private static let decoration: Set<Character> = [" ", "\t", "#", "*", "_", "`", ">", "-", "+", "•", ".", ")"]
    private static let emphasis  : Set<Character> = ["*", "_", "`"]

    private static func afterDecoration(_ line: Substring) -> Substring {
        line.drop { decoration.contains($0) || $0.isWholeNumber }
    }

    /// The comments a line begins to speak of, and what is left of it without their marks.
    private static func opening(of line: Substring, marks: [String: UUID]) -> (ids: [UUID], rest: Substring)? {
        var rest = afterDecoration(line)
        let bold = String(line[..<rest.startIndex].reversed().prefix { emphasis.contains($0) })
        var ids : [UUID] = []
        while let (found, after) = mark(at: rest, marks: marks) {
            ids += found
            rest = after
            // One answer may be to several: `[#3f9a], [#77b0]` or `[#3f9a] and [#77b0]`.
            var next = after.drop { " ,/&+".contains($0) }
            if next.hasPrefix("and ") { next = next.dropFirst(4) }
            if mark(at: next, marks: marks) != nil { rest = next }
        }
        guard !ids.isEmpty else { return nil }

        // Bold that ends with the mark was only for that. Any other goes on in what follows.
        let isOver = !bold.isEmpty && afterPunctuation(rest).hasPrefix(bold)
        if isOver { rest = afterPunctuation(rest).dropFirst(bold.count) }
        rest = afterPunctuation(rest)
        return (ids, bold.isEmpty || isOver || rest.isEmpty ? rest : Substring(bold + rest))
    }

    /// What follows the colon or the dash after a mark.
    private static func afterPunctuation(_ rest: Substring) -> Substring {
        let next = rest.drop { " \t".contains($0) }
        guard let first = next.first, ":-–—".contains(first), next.dropFirst().first.map({ " \t*_`".contains($0) }) ?? true else { return next }

        return next.dropFirst().drop { " \t".contains($0) }
    }

    /// The comments of a mark that begins here, as in `[#3f9a]` or `[#3f9a, #77b0]`, and what follows it.
    private static func mark(at text: Substring, marks: [String: UUID]) -> (ids: [UUID], rest: Substring)? {
        guard text.first == "[", let end = text.prefix(200).firstIndex(of: "]") else { return nil }

        let names = text[text.index(after: text.startIndex)..<end].split { " ,&/#".contains($0) }
        let ids   = names.compactMap { marks[$0.lowercased()] }
        guard !ids.isEmpty, ids.count == names.count else { return nil }

        return (ids, text[text.index(after: end)...])
    }

    /// Whether a line can still turn out to begin with a mark, or is only the decoration of one that is to come.
    private static func isHalfMark(_ line: Substring) -> Bool {
        let rest = afterDecoration(line)
        return rest.isEmpty || rest.first == "[" && rest.count < 200 && !rest.contains("]")
    }

    /// Without the empty lines around them, nor what parts them from the next ones: a rule, or the heading over those.
    private static func trimmed(_ lines: [Substring]) -> String {
        func isBlank(_ line: Substring) -> Bool { line.allSatisfy(\.isWhitespace) }
        func isBreak(_ line: Substring) -> Bool {
            line.hasPrefix("#") && line.drop { $0 == "#" }.first == " "
                || line.count >= 3 && Set(line).count == 1 && "-*_".contains(line.first ?? " ")
        }

        var lines = lines[...]
        while let first = lines.first, isBlank(first) { lines.removeFirst() }
        while let last = lines.last, isBlank(last) || isBreak(last) { lines.removeLast() }
        let text = lines.joined(separator: "\n")
        return String(text[..<(text.lastIndex { !$0.isWhitespace }.map(text.index(after:)) ?? text.startIndex)])
    }
}
