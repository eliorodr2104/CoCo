#if os(macOS)
import AppKit

/// Knows what has a colour in a text that goes on changing.
///
/// The text is read beside the main thread, and again for as long as it is not the one that was read last. Meanwhile
/// every colour goes along with its words, so that nothing waits for the reader and nothing flickers.
@MainActor
final class CodeHighlighter {

    /// What was typed is looked at right then. By the time the reader is done it may be gone.
    private struct Edit {
        /// Where the new text is, and how much longer all of it is with it.
        let range : NSRange
        let delta : Int
        /// Whether a word goes on with it, and a comment.
        let isWord: Bool
        let isLine: Bool
    }

    /// How many edits may come while the text is read. After more of them it is read again, which takes less than to move
    /// all that was found for each.
    private static let limit = 100

    /// From the first to the last, none over another.
    private(set) var tokens: [CodeToken] = []

    /// Hears where the colours are others now.
    var onChange: ((NSRange) -> Void)?

    private let storage : NSTextStorage
    private let language: EditorLanguage
    private let grammars: (any EditorGrammarRegistry)?

    private var isReading = false
    /// What was edited since the reader has the text.
    private var missed: [Edit] = []

    init(
        storage : NSTextStorage,
        language: EditorLanguage,
        grammars: (any EditorGrammarRegistry)?
    ) {
        self.storage  = storage
        self.language = language
        self.grammars = grammars
        read()
    }

    /// Those that some of the characters are in.
    func tokens(in range: NSRange) -> ArraySlice<CodeToken> {
        tokens[Self.index(of: range.location + 1, in: tokens)...].prefix { $0.range.location < range.upperBound }
    }

    /// The text was edited: `edited` is new, and all of it longer by `delta`.
    func follow(
        over edited: NSRange,
        by delta   : Int
    ) {
        let text = storage.mutableString
        func isFree(of characters: CharacterSet) -> Bool {
            edited.length > 0 && text.rangeOfCharacter(from: characters, range: edited).location == NSNotFound
        }
        let edit = Edit(range: edited, delta: delta, isWord: isFree(of: .alphanumerics.inverted), isLine: isFree(of: .newlines))
        move(&tokens, with: edit)
        if isReading { missed.append(edit) } else { read() }
    }

    private func read() {
        guard !language.isPlain else { return }

        isReading = true
        missed    = []
        let text  = storage.snapshot
        Task { [weak self, language, grammars] in
            let found = await CodeReader.tokens(in: text, language: language, from: grammars)
            self?.take(found)
        }
    }

    private func take(_ found: [CodeToken]) {
        isReading = false
        guard missed.count <= Self.limit else { return read() }

        // They are those of an older text, and right all the same wherever that was left alone since.
        var found = found
        for edit in missed { move(&found, with: edit) }
        if !missed.isEmpty { read() }

        let old = tokens
        tokens  = found
        let shorter = min(old.count, found.count)
        var start   = 0
        var end     = 0
        while start < shorter, old[start] == found[start] { start += 1 }
        while end < shorter - start, old[old.count - end - 1] == found[found.count - end - 1] { end += 1 }
        let others = [old, found].map { $0[start..<($0.count - end)] }
        guard let first = others.compactMap(\.first?.range.location).min(), let last = others.compactMap(\.last?.range.upperBound).max() else { return }

        onChange?(NSRange(location: first, length: last - first))
    }

    private func move(
        _ tokens : inout [CodeToken],
        with edit: Edit
    ) {
        let edited = edit.range
        let delta  = edit.delta
        // Where what was replaced ended, before it was.
        let end    = edited.upperBound - delta
        let first  = Self.index(of: edited.location, in: tokens)
        let last   = tokens[first...].firstIndex { $0.range.location >= end } ?? tokens.count
        for index in last..<tokens.count {
            let token = tokens[index]
            tokens[index] = CodeToken(range: NSRange(location: token.range.location + delta, length: token.range.length), kind: token.kind)
        }
        let touched = tokens[first..<last].compactMap { token -> CodeToken? in
            let range   = token.range
            // What is typed right behind a word belongs to it, until the reader says otherwise.
            let isGoing = range.upperBound == end && (token.kind == .comment ? edit.isLine : edit.isWord)
            let start   = range.location < edited.location ? range.location : edited.upperBound
            let stop    = range.upperBound > end ? range.upperBound + delta : isGoing ? edited.upperBound : edited.location
            return stop > start ? CodeToken(range: NSRange(location: start, length: stop - start), kind: token.kind) : nil
        }
        tokens.replaceSubrange(first..<last, with: touched)
    }

    /// The first that ends there or later.
    private static func index(of place: Int, in tokens: [CodeToken]) -> Int {
        var low  = 0
        var high = tokens.count
        while low < high {
            let middle = (low + high) / 2
            if tokens[middle].range.upperBound >= place { high = middle } else { low = middle + 1 }
        }
        return low
    }
}
#endif
