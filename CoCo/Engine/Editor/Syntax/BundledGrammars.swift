import TreeSitterC
import TreeSitterJSON
import TreeSitterSwift

/// The grammars that are part of the app. Each is made the first time it is asked for.
nonisolated struct BundledGrammars: EditorGrammarRegistry {

    private static let swift = EditorGrammar(
        tree_sitter_swift(),
        query: """
        [(comment) (multiline_comment) (shebang_line)] @comment
        (line_string_literal) @string.line
        [(multi_line_string_literal) (raw_string_literal) (regex_literal)] @string
        """
    )

    private static let c = EditorGrammar(
        tree_sitter_c(),
        query: """
        (comment) @comment
        [(string_literal) (char_literal)] @string.line
        """
    )

    /// A key has the colour of a type, as in the chat.
    private static let json = EditorGrammar(
        tree_sitter_json(),
        query: """
        (pair key: (string) @type.line)
        (string) @string.line
        (comment) @comment
        """
    )

    func grammar(for language: String) async -> EditorGrammar? {
        switch language {
        case "swift"                 : Self.swift
        case "c", "h"                : Self.c
        case "json", "jsonc", "json5": Self.json
        default                      : nil
        }
    }
}
