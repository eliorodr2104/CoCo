import Foundation

/// What follows the opening of a code fence: its language and, when the agent names it, the file the code is
/// from, as in ```` ```swift Views/Row.swift ````, ```` ```swift:Views/Row.swift ```` or ```` ```swift title="Row.swift" ````.
nonisolated struct CodeFenceInfo: Sendable, Hashable {

    let language: String?
    let file    : String?

    init(_ info: String?) {
        let words = (info ?? "").split(separator: " ", maxSplits: 1).map(String.init)
        let head  = (words.first ?? "").split(separator: ":", maxSplits: 1).map(String.init)
        var file  = head.count > 1 ? head[1] : nil
        if file == nil, words.count > 1 {
            var rest = words[1].trimmingCharacters(in: .whitespaces)
            for key in ["title=", "file=", "filename="] where rest.hasPrefix(key) {
                rest = String(rest.dropFirst(key.count))
            }
            rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            // Other words after a language are settings, as in `{1,3}` or `showLineNumbers`.
            if rest.contains("."), !rest.contains(where: { " {}=".contains($0) }) { file = rest }
        }
        language  = head.first
        self.file = file
    }
}
