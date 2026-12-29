import Foundation

/// Finds what has a colour in a text, exactly as the chat does it in a block of code.
///
/// The words are the chat's own reader's to tell. Only comments and strings come from the grammar of the language, where
/// there is one, since they need more than a look at each character.
// ponytail: the whole text each time, beside the main thread: 8 ms for 50,000 characters and 150 ms for 900,000. The
// grammar could go on from its last tree, if that is ever too long.
nonisolated enum CodeReader {

    @concurrent
    static func tokens(
        in text      : String,
        language     : EditorLanguage,
        from grammars: (any EditorGrammarRegistry)?
    ) async -> [CodeToken] {
        language.isPlain ? [] : tokens(in: text, language: language.tag, grammar: await grammars?.grammar(for: language.tag))
    }

    /// From the first to the last, none over another.
    static func tokens(
        in text : String,
        language: String,
        grammar : EditorGrammar?
    ) -> [CodeToken] {
        var units = Array(text.utf16)
        let known = grammar?.tokens(in: units) ?? []
        // Nothing is there for the other to find, and every line still ends where it did. A comment is as good as a blank,
        // while a string stands between the words beside it.
        for token in known {
            let mark: UInt16 = token.kind == .comment ? 0x20 : 0
            for place in token.range.location..<token.range.upperBound where units[place] != 0x0A { units[place] = mark }
        }
        var tokens: [CodeToken] = []
        for token in (known + CodeTokenizer.scan(units, language: language).tokens).sorted(by: { $0.range.location < $1.range.location }) {
            // A quote that is not closed yet goes as far as to the next thing the grammar knows.
            if let last = tokens.last, last.range.upperBound > token.range.location {
                let part = NSRange(location: last.range.location, length: token.range.location - last.range.location)
                tokens[tokens.count - 1] = CodeToken(range: part, kind: last.kind)
            }
            tokens.append(token)
        }
        return tokens
    }
}
