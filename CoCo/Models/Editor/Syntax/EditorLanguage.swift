import Foundation

/// The language of a file, as far as its name and its first line tell.
nonisolated struct EditorLanguage: Sendable, Hashable {

    /// Files in a language that has another name than they have.
    private static let known = [
        "resolved": "json", "xcproj": "json", "xcstrings": "json", "jsonl": "json", "ipynb": "json", "geojson": "json",
        "entitlements": "xml", "storyboard": "xml", "xib": "xml", "xcscheme": "xml", "xcworkspacedata": "xml", "xsd": "xml",
        "pyi": "python", "mts": "ts", "cts": "ts", "node": "js", "vue": "html", "svelte": "html", "hxx": "cpp",
        "zshrc": "zsh", "zshenv": "zsh", "zprofile": "zsh", "command": "zsh", "bashrc": "bash", "bash_profile": "bash", "profile": "sh",
        "ruby": "rb", "gemfile": "rb", "podfile": "rb", "rakefile": "rb", "fastfile": "rb", "podspec": "rb",
        "makefile": "make", "mk": "make", "dockerfile": "dockerfile",
    ]

    /// Words to be read, or a table.
    private static let plain: Set = ["", "txt", "text", "log", "csv", "tsv", "rst", "adoc"]

    /// What makes a line a comment, where the chat does not know.
    private static let marks = Dictionary(uniqueKeysWithValues: [
        "toml", "rb", "make", "dockerfile", "gitignore", "gitattributes", "dockerignore", "env", "editorconfig", "ini", "conf",
        "cfg", "properties", "r", "pl", "tf", "cmake", "graphql", "gql", "ex", "exs", "nim", "ps1",
    ].map { ($0, "#") } + ["sql", "lua", "hs", "elm"].map { ($0, "--") })

    /// As the fence of a code block in the chat has it: `swift`, `json`. Empty when nothing tells.
    let tag: String

    init(
        fileNamed name       : String,
        startingWith start   : String = ""
    ) {
        let name   = name.lowercased()
        let ending = (name as NSString).pathExtension
        let word   = ending.isEmpty ? String(name.drop { $0 == "." }) : ending
        let isTold = !ending.isEmpty || name.hasPrefix(".") || Self.known[word] != nil
        let other  = isTold ? word : Self.interpreter(in: start) ?? ""
        tag = Self.known[other] ?? other
    }

    /// Whether it has no colours, no brackets to close and no comments.
    var isPlain: Bool { Self.plain.contains(tag) }

    /// And not words to be read.
    var isCode: Bool { !isPlain && grammar.style != .prose }

    /// Only comments, strings and numbers are told apart, as in any language nobody told CoCo of.
    var isBasic: Bool { isCode && grammar.isNeutral }

    /// Whether what is under a line that ends in a colon is moved in.
    var opensBlocksWithColon: Bool { ["py", "python", "python3", "yaml", "yml"].contains(tag) }

    /// What a line is put between to be a comment. The second is empty for most, and both where there are none.
    var commentMarks: (open: String, close: String) {
        guard !isPlain else { return ("", "") }

        if let mark = Self.marks[tag] ?? grammar.lineComments.first { return (mark, "") }
        return grammar.blockComment ?? ("", "")
    }

    private var grammar: CodeGrammar { CodeGrammar.named(tag) }

    /// What the first line has the file run by: `zsh` in `#!/bin/zsh`.
    private static func interpreter(in start: String) -> String? {
        guard start.hasPrefix("#!"), let line = start.split(whereSeparator: \.isNewline).first else { return nil }

        return line.dropFirst(2).split(separator: " ")
            .map { ($0 as NSString).lastPathComponent }
            .first { $0 != "env" && !$0.hasPrefix("-") }
    }
}
