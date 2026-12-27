import Foundation

/// CodeTokenizer finds the tokens of a code block in one forward pass over
/// its UTF-16 units, by the fence's language (`CodeGrammar`).
///
/// Linear by construction: every step consumes at least one unit, and the
/// look ahead at a position is bounded by the longest delimiter, or re-reads
/// only the blanks a key lookup skips and the one name after a label, which
/// the pass then consumes. Tokens never overlap and come in order. Pure: any
/// thread, no state between calls.
nonisolated enum CodeTokenizer {

    /// The tokens of `source` in `language`, and how many units the pass
    /// inspected, which a test compares with the source's length.
    static func scan(_ source: String, language: String?) -> (tokens: [CodeToken], inspected: Int) {
        scan(Array(source.utf16), language: language)
    }

    static func scan(_ units: [UInt16], language: String?) -> (tokens: [CodeToken], inspected: Int) {
        var scanner = Scanner(units: units, grammar: CodeGrammar.named(language))
        scanner.run()
        return (scanner.tokens, scanner.inspected)
    }

    static func tokens(in source: String, language: String?) -> [CodeToken] {
        scan(source, language: language).tokens
    }

    private struct Scanner {

        let units  : [UInt16]
        let grammar: CodeGrammar
        var tokens : [CodeToken] = []
        var inspected = 0

        private static let get          = Array("get".utf16)
        private static let setter       = Array("(set)".utf16)
        private static let accessorEnds = [" {", " }", " set", " async", " throws"].map { Array($0.utf16) }

        private let lineComments: [[UInt16]]
        private let blockOpen   : [UInt16]?
        private let blockClose  : [UInt16]?
        private var index      = 0
        /// Where the last thing read ends, but for blanks and comments.
        private var lastEnd    = 0
        private var isInTag    = false
        private var braceDepth = 0
        /// In a shell, whether the next word is the name of a command.
        private var opensCommand = true

        init(units: [UInt16], grammar: CodeGrammar) {
            self.units        = units
            self.grammar      = grammar
            self.lineComments = grammar.lineComments.map { Array($0.utf16) }
            self.blockOpen    = grammar.blockComment.map { Array($0.open.utf16) }
            self.blockClose   = grammar.blockComment.map { Array($0.close.utf16) }
        }

        mutating func run() {
            while index < units.count {
                let start = index
                step()
                // Every step moves forward; one that did not would loop.
                if index == start { index += 1 }
            }
        }

        private mutating func step() {
            let unit = units[index]
            inspected += 1

            if let open = blockOpen, let close = blockClose, matches(open, at: index) {
                let end = find(close, from: index + open.count)
                add(index, end, .comment)
                return
            }
            if lineComments.contains(where: { matches($0, at: index) }), opensComment(at: index) {
                add(index, lineEnd(from: index), .comment)
                return
            }
            defer { if !isBlank(unit) { lastEnd = index } }

            if grammar.style == .markup, !isInTag {
                markupText(unit)
                return
            }
            if grammar.style == .prose {
                prose(unit)
                return
            }
            if grammar.quotes.contains(unit), opensString(unit, at: index) {
                string(unit)
                return
            }
            if isDigit(unit), !isWordCharacter(at: index - 1), grammar.style != .swift || !matches([0x24], at: index - 1) {
                number()
                return
            }
            if grammar.markers.contains(unit), isIdentifierStart(at: index + 1) {
                let start = index
                index += 1
                identifierEnd()
                add(start, index, .keyword)
                return
            }
            if grammar.dollarVariables, unit == 0x24, isIdentifier(at: index + 1) {
                let start = index
                index += 1
                identifierEnd()
                add(start, index, .type)
                return
            }
            if grammar.style == .shell, shellWord(unit) { return }
            if isIdentifierStart(at: index) {
                word()
                return
            }
            punctuation(unit)
        }

        // MARK: Tokens

        private mutating func string(_ quote: UInt16) {
            let start = index
            let isTriple = grammar.tripleQuotes && (quote == .quote || quote == .apostrophe)
                && matches([quote, quote, quote], at: index)
            if isTriple {
                add(start, find([quote, quote, quote], from: index + 3), .string)
                return
            }
            let spansLines = grammar.multiline.contains(quote)
            index += 1
            while index < units.count {
                let unit = units[index]
                inspected += 1
                if unit == 0x5C {
                    index = min(units.count, index + 2)
                    continue
                }
                if unit == quote {
                    index += 1
                    break
                }
                if unit == 0x0A, !spansLines { break }
                index += 1
            }
            let kind: CodeToken.Kind = grammar.style == .json && nextIsColon() ? .type : .string
            add(start, index, kind)
        }

        private mutating func number() {
            let start = index
            while index < units.count, isIdentifier(at: index) || (units[index] == 0x2E && isDigit(at: index + 1)) {
                inspected += 1
                index += 1
            }
            add(start, index, .number)
        }

        /// The name of a command, or a flag. Anything else is a word as in any language.
        private mutating func shellWord(_ unit: UInt16) -> Bool {
            let isFlag    = unit == 0x2D && (index == 0 || isBlank(units[index - 1]))
            let isCommand = opensCommand && (isIdentifierStart(at: index) || unit == 0x2E || unit == 0x2F)
            guard isFlag || isCommand else { return false }

            opensCommand = false
            let start    = index
            // Up to a blank or what ends a word: = ; & | )
            while index < units.count, !isBlank(units[index]), ![0x3D, 0x3B, 0x26, 0x7C, 0x29].contains(units[index]) {
                inspected += 1
                index += 1
            }
            add(start, index, isFlag ? .type : .keyword)
            return true
        }

        /// An identifier: a keyword, a type-like name, a YAML key or a CSS property, or plain.
        private mutating func word() {
            let start = index
            identifierEnd()
            let text  = String(decoding: units[start..<index], as: UTF16.self)
            let first = units[start]
            if grammar.keywords.contains(text) {
                if grammar.style != .swift || !isName(text, from: start) { add(start, index, .keyword) }
            } else if grammar.style == .swift, text == "get" || text == "set", isAccessor(from: start) {
                add(start, index, .keyword)
            } else if grammar.types.contains(text) || (grammar.capitalIsType && first >= 0x41 && first <= 0x5A) {
                add(start, index, .type)
            } else if grammar.style == .yaml, isLineStart(before: start), nextIsColon() {
                add(start, index, .type)
            } else if grammar.style == .stylesheet, braceDepth > 0, nextIsColon() {
                add(start, index, .type)
            } else if grammar.style == .markup, isInTag {
                add(start, index, .type)
            }
        }

        /// Whether the `get` or `set` from `start` to `index` is an accessor of a property, or that of `private(set)`.
        private func isAccessor(from start: Int) -> Bool {
            guard lastEnd > 0 else { return false }

            if matches(Self.setter, at: start - 1) {
                return tokens.last?.kind == .keyword && tokens.last?.range.upperBound == start - 1
            }
            // The first in its braces is `get`. Another one comes after it, or after its code.
            let isNext = units[lastEnd - 1] == 0x7D || matches(Self.get, at: lastEnd - 3)
            return (isNext || units[lastEnd - 1] == 0x7B && matches(Self.get, at: start))
                && Self.accessorEnds.contains { matches($0, at: index) }
        }

        /// Whether a keyword of Swift, from `start` to `index`, only names something where it is.
        private mutating func isName(_ keyword: String, from start: Int) -> Bool {
            guard lastEnd > 0, !CodeGrammar.strictSwiftKeywords.contains(keyword) else { return false }

            if CodeGrammar.swiftModifiers.contains(keyword), !matches([0x20], at: index) || !isIdentifierStart(at: index + 1) {
                return true
            }
            switch units[lastEnd - 1] {
            case .backtick:
                return lastEnd == start && matches([.backtick], at: index)
            case 0x2E:
                // A member's, unless that is the end of a range.
                return lastEnd < 2 || units[lastEnd - 2] != 0x2E
            case 0x28, 0x2C, 0x5B:
                // Behind ( , or [ it is a label before a colon, or before the name of a parameter and its colon.
                let next = index
                defer { index = next }
                if nextIsColon() { return true }
                while index < units.count, isBlank(units[index]) { index += 1 }
                guard index > next, isIdentifierStart(at: index) else { return false }

                identifierEnd()
                return nextIsColon()
            default:
                return false
            }
        }

        private mutating func markupText(_ unit: UInt16) {
            guard unit == 0x3C else {
                index += 1
                return
            }
            // A tag's name reads as a keyword; its attributes and values follow inside it.
            let start = index
            index += 1
            if index < units.count, units[index] == 0x2F || units[index] == 0x3F || units[index] == 0x21 {
                index += 1
            }
            if isIdentifierStart(at: index) {
                identifierEnd()
                add(start + 1, index, .keyword)
                isInTag = true
            }
        }

        /// Words to be read: only headings and code stand out.
        private mutating func prose(_ unit: UInt16) {
            guard unit == .hash || unit == .backtick else {
                index += 1
                return
            }
            let start = index
            while index < units.count, units[index] == unit { index += 1 }
            let marks = Array(units[start..<index])
            if unit == .hash {
                if index < units.count, isBlank(units[index]), isLineStart(before: start) { add(start, lineEnd(from: index), .keyword) }
            } else if marks.count > 2, isLineStart(before: start) {
                codeBlock(marks)
            } else {
                var end = index
                while end < units.count, units[end] != 0x0A, !matches(marks, at: end) {
                    inspected += 1
                    end += 1
                }
                // Without a second one, no other on the line has its own either, or they are shorter and hardly meant.
                if matches(marks, at: end) { add(start, end + marks.count, .string) } else { index = end }
            }
        }

        /// Code within words, up to the next line that begins with `fence`: in the colours of its own language.
        private mutating func codeBlock(_ fence: [UInt16]) {
            let info  = index
            add(index - fence.count, lineEnd(from: info), .comment)
            let start = index
            // Markdown within it has a shorter fence again, so it only ever goes a few deep.
            let named = fence.count < 8 ? CodeFenceInfo(String(decoding: units[info..<start], as: UTF16.self)).language : nil
            var end   = units.count
            while index < units.count {
                index += 1
                while index < units.count, units[index] == 0x20 || units[index] == 0x09 { index += 1 }
                if matches(fence, at: index) {
                    end = index
                    break
                }
                index = lineEnd(from: index)
            }
            let code = CodeTokenizer.scan(Array(units[start..<end]), language: named)
            inspected += code.inspected
            tokens    += code.tokens.map {
                CodeToken(range: NSRange(location: start + $0.range.location, length: $0.range.length), kind: $0.kind)
            }
            add(end, lineEnd(from: end), .comment)
        }

        private mutating func punctuation(_ unit: UInt16) {
            switch unit {
            // A new line, ; & | or ( starts a command.
            case 0x0A, 0x3B, 0x26, 0x7C, 0x28: opensCommand = true
            case 0x7B: braceDepth += 1
            case 0x7D: braceDepth = max(0, braceDepth - 1)
            case 0x3E: isInTag = false
            case 0x23 where grammar.style == .stylesheet && isIdentifier(at: index + 1):
                // A hex colour reads as a number.
                let start = index
                index += 1
                identifierEnd()
                add(start, index, .number)
                return
            default: break
            }
            index += 1
        }

        // MARK: Looking

        private func matches(_ pattern: [UInt16], at position: Int) -> Bool {
            guard position >= 0, position + pattern.count <= units.count else { return false }
            for (offset, unit) in pattern.enumerated() where units[position + offset] != unit { return false }
            return true
        }

        /// The end of the first `pattern` from `position`, or the end of the source.
        private mutating func find(_ pattern: [UInt16], from position: Int) -> Int {
            var cursor = position
            while cursor + pattern.count <= units.count {
                inspected += 1
                if matches(pattern, at: cursor) { return cursor + pattern.count }
                cursor += 1
            }
            return units.count
        }

        private mutating func lineEnd(from position: Int) -> Int {
            var cursor = position
            while cursor < units.count, units[cursor] != 0x0A {
                inspected += 1
                cursor += 1
            }
            return cursor
        }

        private func opensComment(at position: Int) -> Bool {
            guard grammar.commentNeedsSpace else { return true }
            return position == 0 || isBlank(units[position - 1])
        }

        private func opensString(_ quote: UInt16, at position: Int) -> Bool {
            guard quote == .apostrophe else { return true }
            // An apostrophe inside a word is not a string, and a lifetime such as 'a has no closing quote near.
            if grammar.guardsApostrophe, isWordCharacter(at: position - 1) { return false }
            guard grammar.apostropheIsCharacter else { return true }
            let isEscape = position + 1 < units.count && units[position + 1] == 0x5C
            return isEscape || (position + 2 < units.count && units[position + 2] == .apostrophe)
        }

        /// True when the next non-blank unit on the line is a colon. The blanks
        /// read here are the ones the pass consumes next, so the pass stays linear.
        private mutating func nextIsColon() -> Bool {
            var cursor = index
            while cursor < units.count, units[cursor] == 0x20 || units[cursor] == 0x09 {
                inspected += 1
                cursor += 1
            }
            return cursor < units.count && units[cursor] == 0x3A
        }

        /// True when only indentation and list dashes precede `position` on its
        /// line. It re-reads the blanks the pass consumed before this word, once.
        private mutating func isLineStart(before position: Int) -> Bool {
            var cursor = position - 1
            while cursor >= 0, units[cursor] == 0x20 || units[cursor] == 0x09 || units[cursor] == 0x2D {
                inspected += 1
                cursor -= 1
            }
            return cursor < 0 || units[cursor] == 0x0A
        }

        private mutating func identifierEnd() {
            while index < units.count, isIdentifier(at: index) {
                inspected += 1
                index += 1
            }
        }

        private func isIdentifierStart(at position: Int) -> Bool {
            guard position >= 0, position < units.count else { return false }
            let unit = units[position]
            return isLetter(unit) || unit == 0x5F || unit >= 0x80
        }

        private func isIdentifier(at position: Int) -> Bool {
            guard position >= 0, position < units.count else { return false }
            let unit = units[position]
            return isLetter(unit) || isDigit(unit) || unit == 0x5F || unit >= 0x80
                || (unit == 0x2D && (grammar.style == .stylesheet || grammar.style == .markup))
        }

        /// A letter, digit or underscore: what a number or apostrophe after it would belong to.
        private func isWordCharacter(at position: Int) -> Bool {
            guard position >= 0, position < units.count else { return false }
            let unit = units[position]
            return isLetter(unit) || isDigit(unit) || unit == 0x5F || unit >= 0x80
        }

        private func isDigit(at position: Int) -> Bool {
            position >= 0 && position < units.count && isDigit(units[position])
        }

        private func isDigit(_ unit: UInt16) -> Bool { unit >= 0x30 && unit <= 0x39 }

        private func isLetter(_ unit: UInt16) -> Bool { (unit | 0x20) >= 0x61 && (unit | 0x20) <= 0x7A }

        private func isBlank(_ unit: UInt16) -> Bool { unit == 0x20 || unit == 0x09 || unit == 0x0A }

        private mutating func add(_ start: Int, _ end: Int, _ kind: CodeToken.Kind) {
            index = max(index, end)
            guard end > start else { return }
            tokens.append(CodeToken(range: NSRange(location: start, length: end - start), kind: kind))
        }
    }
}
