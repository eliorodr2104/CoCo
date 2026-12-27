import Foundation
import SwiftTreeSitter

/// Finds the comments and the strings of a language as whoever runs it does: with quotes in quotes, raw strings and
/// regular expressions, where a look at one character after another goes wrong.
nonisolated struct EditorGrammar: Sendable {

    private static let kinds: [String: CodeToken.Kind] = ["comment": .comment, "string": .string, "type": .type]

    private let language: Language
    private let query   : Query

    /// `query` calls what it finds by its kind, with `.line` after that for what is between quotes in a single line. Nil
    /// when it asks for what the language does not have.
    init?(
        _ language: OpaquePointer,
        query     : String
    ) {
        let language = Language(language)
        guard let query = try? Query(language: language, data: Data(query.utf8)) else { return nil }

        self.language = language
        self.query    = query
    }

    /// From the first to the last, none within another.
    ///
    /// After a quote that is not closed yet everything would be taken for its opposite, so it ends there.
    func tokens(in units: [UInt16]) -> [CodeToken] {
        let parser = Parser()
        guard (try? parser.setLanguage(language)) != nil, let tree = parser.parse(Self.text(of: units)) else { return [] }

        let found = query.execute(in: tree).flatMap(\.captures).sorted {
            ($0.range.location, $1.range.length, $0.patternIndex) < ($1.range.location, $0.range.length, $1.patternIndex)
        }
        var tokens: [CodeToken] = []
        for capture in found where capture.range.location >= tokens.last?.range.upperBound ?? 0 {
            guard let kind = capture.nameComponents.first.flatMap({ Self.kinds[$0] }), let place = Range(capture.range) else { continue }
            if capture.nameComponents.count > 1 {
                if units[place].contains(0x0A) { break }
                // Without its quote at the end the grammar only guessed, and the words tell it better.
                guard [0x22, 0x27].contains(units[place].last) else { continue }
            }
            tokens.append(CodeToken(range: capture.range, kind: kind))
        }
        return tokens
    }

    /// Has dashes for two things the grammar of Swift gets wrong. It takes a regular expression to end at a slash behind a
    /// `\`, which in no language ends anything, and a string that begins with `/*` for a comment. A real one right behind a
    /// quote is found by the words, as is all the grammar does not know.
    private static func text(of units: [UInt16]) -> String {
        var units = units
        var place = 0
        while place + 1 < units.count {
            let isEscape = units[place] == 0x5C
            if units[place + 1] == 0x2F {
                if isEscape {
                    (units[place], units[place + 1]) = (0x2D, 0x2D)
                } else if units[place] == 0x22, place + 2 < units.count, units[place + 2] == 0x2A {
                    units[place + 1] = 0x2D
                }
            }
            place += isEscape ? 2 : 1
        }
        return String(decoding: units, as: UTF16.self)
    }
}
