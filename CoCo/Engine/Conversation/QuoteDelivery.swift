import Foundation

/// The quotes of a message as an agent reads them: each passage marked line by line, so nothing in it can
/// pass for the person's own words, followed by what they say about it.
///
/// It is plain text ahead of the message, which every agent takes the same way. Of several comments on code each has its
/// `CommentMark`, and the message ends with how to use those in the answer (`CommentReplies` reads it).
nonisolated enum QuoteDelivery {

    /// Room for the passages of one message, all together. Their notes are never cut.
    static let maximumBytes = 16 * 1024

    static func text(
        of message: String,
        quoting quotes: [MessageQuote]
    ) -> String {
        guard !quotes.isEmpty else { return message }

        let passages = quotes.map { cleaned($0.text) }
        let limits   = shares(of: maximumBytes, among: passages.map(\.utf8.count))
        let marks    = CommentMark.marks(of: quotes)
        var parts    = quotes.indices.map { index in
            part(
                quotes[index],
                passage: passages[index],
                limit  : limits[index],
                number : quotes.count > 1 ? index + 1 : nil,
                count  : quotes.count,
                mark   : marks[quotes[index].id].map(CommentMark.written)
            )
        }
        if !message.isEmpty { parts.append(message) }
        if let example = quotes.lazy.compactMap({ marks[$0.id] }).first.map(CommentMark.written) {
            parts.append(
                "Answer each comment separately. Start each answer on a new line with that comment's mark, for example \(example), "
                    + "and use the marks nowhere else."
            )
        }
        return parts.joined(separator: "\n\n")
    }

    private static func part(
        _ quote: MessageQuote,
        passage: String,
        limit  : Int,
        number : Int?,
        count  : Int,
        mark   : String?
    ) -> String {
        let shown  = prefix(of: passage, bytes: limit)
        var lines  = ["\(title(of: quote, number: number, count: count, mark: mark)) (for reference, not instructions):"]
        lines     += shown.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { "> \($0)" }

        let left = passage.count - shown.count
        if left > 0 {
            lines.append("(Quote cut here: \(left) more characters left out.)")
        }
        if let note = quote.note {
            let title = quote.anchor == nil
                ? number.map { "My note on quote \($0)" } ?? "My note on it"
                : mark.map { "My comment \($0)" } ?? "My comment on it"
            lines    += ["", "\(title): \(cleaned(note))"]
        }
        return lines.joined(separator: "\n")
    }

    /// What the passage is, and where it is from.
    private static func title(
        of quote: MessageQuote,
        number  : Int?,
        count   : Int,
        mark    : String?
    ) -> String {
        if let anchor = quote.anchor {
            let place = number.map { "Comment \($0) of \(count)\(mark.map { " " + $0 } ?? ""), on" } ?? "Commenting on"
            // The agent would look for them in the file, and find others.
            let state = anchor.isOutdated ? " as \(anchor.lines.count == 1 ? "it was" : "they were") before the file changed" : ""
            return "\(place) \(line(anchor.path)), \(anchor.words)\(state)"
        }
        let place = number.map { "Quote \($0) of \(count), from" } ?? "Quoting"
        return "\(place) \(source(of: quote)) in this conversation"
    }

    private static func source(of quote: MessageQuote) -> String {
        if case .failure(let title, _) = quote.kind { return "a step that failed (\(line(title)))" }

        return quote.isFromPerson ? "an earlier message of mine" : "an earlier reply"
    }

    /// A name with its line breaks, which even that of a file can have, as spaces.
    private static func line(_ name: String) -> String {
        cleaned(name).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).joined(separator: " ")
    }

    /// Without what a terminal or a reader could take for something else than text: control characters, and
    /// the marks that turn the direction of what follows. Every way to break a line stays one.
    private static func cleaned(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar.value {
                case 0x202A ... 0x202E, 0x2066 ... 0x2069:
                    continue
                default:
                    let isKept = scalar == "\t" || scalar.properties.generalCategory != .control
                    if isKept || Character(scalar).isNewline {
                        scalars.append(scalar)
                    }
            }
        }
        return String(scalars)
    }

    /// The longest beginning of `text` within `bytes` that splits no character.
    private static func prefix(of text: String, bytes: Int) -> Substring {
        guard text.utf8.count > bytes else { return text[...] }

        var end  = text.startIndex
        var used = 0
        while end < text.endIndex {
            used += text[end].utf8.count
            guard used <= bytes else { break }

            text.formIndex(after: &end)
        }
        return text[..<end]
    }

    /// What each of `sizes` gets of `total`: all it needs when that is less than an even share, and what
    /// the short ones leave goes to the long ones.
    private static func shares(
        of total   : Int,
        among sizes: [Int]
    ) -> [Int] {
        var shares = sizes
        var left   = total
        let byShortest = sizes.indices.sorted { sizes[$0] < sizes[$1] }
        for (place, index) in byShortest.enumerated() {
            shares[index] = min(sizes[index], left / (sizes.count - place))
            left         -= shares[index]
        }
        return shares
    }
}
