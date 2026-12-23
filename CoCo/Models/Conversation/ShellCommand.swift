import Foundation

/// A command line as an agent wrote it, cut where the shell cuts it, so it can be read a step per line.
///
/// It only reads: what is copied is always the command as written. A script it cannot cut safely (a loop, a
/// here document, an open quote) stays whole.
nonisolated struct ShellCommand: Sendable, Hashable {

    struct Part: Sendable, Hashable {
        /// What ties it to the part before: `&&`, `||`, `|`, `;`, or nothing for the first and for a new line.
        let link : String?
        let text : String
        let words: [String]
    }

    /// A line longer than this goes on in the next one, from a flag.
    static let lineLength = 68

    let parts: [Part]
    /// Whether it was cut: a script that is not keeps its own lines.
    private let isCut: Bool

    init(_ raw: String) {
        let text = Self.unwrapped(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        if let parts = Self.cut(text) {
            self.parts = parts
            isCut      = true
        } else {
            parts = [Part(link: nil, text: text, words: text.split(whereSeparator: \.isWhitespace).map(String.init))]
            isCut = false
        }
    }

    /// The whole command, a part per line and long parts folded at their flags.
    var formatted: String {
        guard isCut else { return parts[0].text }

        return parts.enumerated().map { index, part in
            let start  = index == 0 ? "" : part.link.map { "  \($0) " } ?? ""
            let indent = String(repeating: " ", count: start.count + 4)
            return start + Self.folded(part, indent: indent, taken: start.count)
        }
        .joined(separator: "\n")
    }

    /// The whole command on one line.
    var line: String {
        guard isCut else { return parts[0].text.replacingOccurrences(of: "\n", with: " ") }

        return parts.enumerated().map { index, part in
            index == 0 ? part.text : part.link == ";" ? "; \(part.text)" : " \(part.link ?? ";") \(part.text)"
        }
        .joined()
    }

    /// What the command is, in a word or two: `swift test`, `git status`, `xcodebuild`. Of a chain, the last one
    /// that does more than get ready, and not what its output is piped through.
    var title: String {
        let main  = parts.last { part in
            part.link != "|" && Self.invocation(of: part).first.map { !Self.preparations.contains($0) } ?? false
        } ?? parts[0]
        let words = Self.invocation(of: main)
        guard let program = words.first else { return line }

        let name = (program as NSString).lastPathComponent
        let next = name == "git" ? Self.gitArguments(words).first : words.dropFirst().first
        guard Self.hasSubcommands.contains(name), let next, next.allSatisfy({ $0.isLetter || $0 == "-" || $0 == ":" }), !next.hasPrefix("-")
        else { return name }

        return "\(name) \(next)"
    }

    /// What each Git call in the command was asked: its subcommand, then the arguments.
    var gitCalls: [[String]] {
        parts.compactMap { part in
            let words = Self.invocation(of: part)
            guard let program = words.first, (program as NSString).lastPathComponent == "git" else { return nil }

            let arguments = Self.gitArguments(words)
            return arguments.isEmpty ? nil : arguments
        }
    }

    /// The folder its last Git call ran in, started from `folder`: nil when only the shell could tell.
    func gitDirectory(from folder: URL?) -> URL? {
        var folder = folder
        var found  : URL?
        for part in parts {
            let words = Self.invocation(of: part)
            guard let program = words.first else { continue }

            if program == "cd", let place = words.dropFirst().first(where: { !$0.hasPrefix("-") }) {
                folder = Self.folder(place, in: folder)
            } else if (program as NSString).lastPathComponent == "git" {
                let options = words.dropLast(Self.gitArguments(words).count)
                found = options.firstIndex(of: "-C").flatMap { options.indices.contains($0 + 1) ? Self.folder(options[$0 + 1], in: folder) : nil }
                    ?? (options.contains("-C") ? nil : folder)
            }
        }
        return found
    }

    private static func folder(_ word: String, in folder: URL?) -> URL? {
        guard !word.contains(where: { "$`*?".contains($0) }) else { return nil }

        var path = word.replacingOccurrences(of: "\\ ", with: " ")
        if path.count > 1, let quote = path.first, "'\"".contains(quote), path.last == quote { path = String(path.dropFirst().dropLast()) }
        path = (path as NSString).expandingTildeInPath
        return path.hasPrefix("/") ? URL(filePath: path) : folder?.appending(path: path).standardizedFileURL
    }

    private static let preparations: Set = ["cd", "echo", "export", "mkdir", "set", "sleep", "source", "true"]
    private static let hasSubcommands: Set = [
        "git", "swift", "npm", "npx", "pnpm", "yarn", "bun", "cargo", "go", "docker", "kubectl", "brew", "gh", "xcrun", "make", "pod", "uv", "pip", "pip3",
    ]

    /// The words of a part from its program on, past the variables set for it.
    private static func invocation(of part: Part) -> [String] {
        Array(part.words.drop { $0.contains("=") && !$0.hasPrefix("-") && !$0.hasPrefix("\"") && !$0.hasPrefix("'") })
    }

    /// The words after `git` and after the options that come before a subcommand.
    private static func gitArguments(_ words: [String]) -> [String] {
        var rest = words.dropFirst()
        while let word = rest.first, word.hasPrefix("-") {
            rest = rest.dropFirst(["-C", "-c", "--git-dir", "--work-tree"].contains(word) ? 2 : 1)
        }
        return Array(rest)
    }

    // MARK: Cutting

    /// The command inside `zsh -lc '…'`, which is how some agents run everything.
    private static func unwrapped(_ text: String) -> String {
        guard let match = text.wholeMatch(of: /(?s)(?:\/\S*\/)?(?:ba|z|da)?sh\s+-[a-z]*c\s+(['"])(.*)\1/) else { return text }

        let inner = String(match.2)
        if match.1 == "'" {
            let plain = inner.replacingOccurrences(of: #"'\''"#, with: "\u{0}").replacingOccurrences(of: #"'"'"'"#, with: "\u{0}")
            return plain.contains("'") ? text : plain.replacingOccurrences(of: "\u{0}", with: "'")
        }
        guard inner.firstMatch(of: /(?:^|[^\\])"/) == nil else { return text }

        return inner.replacing(/\\(["$`\\])/) { String($0.1) }
    }

    /// The parts, or nil for what is not a plain chain of commands.
    private static func cut(_ text: String) -> [Part]? {
        guard !text.isEmpty, !text.contains("<<"), text.firstMatch(of: /(?:^|[\s;])(?:do|then|case|function)\s/) == nil else { return nil }

        let characters = Array(text)
        var parts: [Part]   = []
        var words: [String] = []
        var start = 0
        var word  = ""
        var link: String?
        var quote: Character?
        var depth = 0
        var index = 0

        func endWord() {
            if !word.isEmpty { words.append(word) }
            word = ""
        }
        func endPart(at end: Int) {
            endWord()
            let written = String(characters[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !written.isEmpty { parts.append(Part(link: parts.isEmpty ? nil : link, text: written, words: words)) }
            words = []
        }

        while index < characters.count {
            let character = characters[index]
            if character == "\\", quote != "'", index + 1 < characters.count {
                // A line that goes on in the next is one line.
                word += characters[index + 1] == "\n" ? "" : String(characters[index...index + 1])
                index += 2
                continue
            }
            if let open = quote {
                word.append(character)
                if character == open { quote = nil }
                index += 1
                continue
            }
            let next = index + 1 < characters.count ? characters[index + 1] : nil
            switch character {
            case "'", "\"", "`":
                quote = character
                word.append(character)
            case "(", "{":
                depth += 1
                word.append(character)
            case ")", "}":
                depth -= 1
                word.append(character)
            case "&" where depth == 0 && next == "&", "|" where depth == 0 && next == "|":
                endPart(at: index)
                link   = character == "&" ? "&&" : "||"
                index += 1
                start  = index + 1
            case "|" where depth == 0, ";" where depth == 0, "\n" where depth == 0:
                endPart(at: index)
                link  = character == "\n" ? nil : String(character)
                start = index + 1
            case "#" where word.isEmpty:
                // A comment can hold anything, quotes too.
                return nil
            case _ where character.isWhitespace:
                endWord()
            default:
                word.append(character)
            }
            index += 1
        }
        guard quote == nil, depth == 0 else { return nil }

        endPart(at: characters.count)
        return parts.isEmpty ? nil : parts
    }

    private static func folded(
        _ part: Part,
        indent: String,
        taken : Int
    ) -> String {
        guard part.text.count + taken > lineLength, !part.text.contains("\n") else { return part.text }

        // A flag stays with what follows it.
        var groups: [String] = []
        for word in part.words {
            if groups.isEmpty || word.hasPrefix("-") { groups.append(word) } else { groups[groups.count - 1] += " \(word)" }
        }
        var lines  = [""]
        var length = taken
        for group in groups {
            if lines.last?.isEmpty == false, length + 1 + group.count > lineLength {
                lines.append(indent + group)
                length = indent.count + group.count
            } else {
                lines[lines.count - 1] += (lines.last?.isEmpty == true ? "" : " ") + group
                length += group.count + 1
            }
        }
        return lines.joined(separator: "\n")
    }
}
