import Foundation

/// Words to look for in a text, and how they are put in another's place.
nonisolated struct TextQuery: Sendable, Hashable, Codable {

    var words       = ""
    var matchesCase = false
    /// The words are a regular expression, and what takes their place can have its groups in it, as `$1`.
    var isPattern   = false

    /// Where they are, from the first place to the last. Nil when they are no pattern that can be read.
    @concurrent
    func places(in text: String) async -> [NSRange]? {
        guard !words.isEmpty else { return [] }

        return matches(in: text) { match, _ in match.range }
    }

    /// Puts `replacement` in all of those places.
    @concurrent
    func edits(in text: String, putting replacement: String) async -> [TextEdit] {
        matches(in: text) { edit(for: $0, by: $1, in: text, putting: replacement) } ?? []
    }

    /// Puts `replacement` in one of those places. Nil when the words are not there.
    func edit(at place: NSRange, in text: String, putting replacement: String) -> TextEdit? {
        guard let expression, place.upperBound <= (text as NSString).length,
              let match = expression.firstMatch(in: text, options: [.withTransparentBounds, .withoutAnchoringBounds], range: place),
              match.range == place else { return nil }

        return edit(for: match, by: expression, in: text, putting: replacement)
    }

    private var expression: NSRegularExpression? {
        var options: NSRegularExpression.Options = isPattern ? .anchorsMatchLines : .ignoreMetacharacters
        if !matchesCase { options.insert(.caseInsensitive) }
        return words.isEmpty ? nil : try? NSRegularExpression(pattern: words, options: options)
    }

    private func matches<Value>(
        in text: String,
        _ value: (NSTextCheckingResult, NSRegularExpression) -> Value
    ) -> [Value]? {
        guard let expression else { return nil }

        var values: [Value] = []
        let whole = NSRange(location: 0, length: (text as NSString).length)
        // A pattern can take forever, and tells of its progress for that to be stopped.
        expression.enumerateMatches(in: text, options: .reportProgress, range: whole) { match, _, stop in
            if Task.isCancelled { stop.pointee = true }
            if let match, match.range.length > 0 { values.append(value(match, expression)) }
        }
        return values
    }

    private func edit(
        for match: NSTextCheckingResult,
        by expression: NSRegularExpression,
        in text: String,
        putting replacement: String
    ) -> TextEdit {
        TextEdit(
            range: match.range,
            text : isPattern ? expression.replacementString(for: match, in: text, offset: 0, template: replacement) : replacement
        )
    }
}
