#if os(macOS)
import Foundation

/// The line an agent is started with, as it would be typed in a shell, and what each part of it is.
///
/// It is made of the parts themselves and not read back from a line, so a path with spaces is one part whatever is in it.
nonisolated struct ProviderCommandLine: Sendable, Hashable {

    struct Token: Sendable, Hashable {

        enum Kind: Sendable, Hashable {
            /// Where the executable is, up to its name.
            case folder
            case executable
            case flag
            case value
            /// A value that needs quotes.
            case quoted
            /// What only joins the others, such as `=`.
            case mark
        }

        let kind: Kind
        let text: String
    }

    /// The words that stay together when there is no room for all of them on one line: the executable, and each flag,
    /// with the values after it. Between two words is a space; the tokens of a word touch.
    let groups: [[[Token]]]

    init(
        executable: String,
        arguments : [String] = []
    ) {
        let command = Self.executable(executable.trimmingCharacters(in: .whitespacesAndNewlines))
        var groups  = command.isEmpty ? [] : [[command]]
        for argument in arguments {
            let word = Self.word(argument)
            if word.first?.kind == .flag || groups.isEmpty {
                groups.append([word])
            } else {
                groups[groups.count - 1].append(word)
            }
        }
        self.groups = groups
    }

    init(_ profile: ProviderProfile) {
        self.init(executable: profile.executable, arguments: profile.arguments)
    }

    var words: [[Token]] { groups.flatMap(\.self) }

    /// All of it on one line, for a shell to take as it is.
    var text: String {
        words.map { $0.map(\.text).joined() }.joined(separator: " ")
    }

    private static func executable(_ path: String) -> [Token] {
        guard !path.isEmpty else { return [] }
        guard !needsQuotes(path) else { return [Token(kind: .executable, text: quoted(path))] }
        guard let slash = path.lastIndex(of: "/"), path.index(after: slash) < path.endIndex else {
            return [Token(kind: .executable, text: path)]
        }
        return [
            Token(kind: .folder, text: String(path[...slash])),
            Token(kind: .executable, text: String(path[path.index(after: slash)...])),
        ]
    }

    private static func word(_ argument: String) -> [Token] {
        guard argument.hasPrefix("-"), argument.contains(where: { $0 != "-" }) else { return [value(argument)] }
        guard let equals = argument.firstIndex(of: "=") else {
            return needsQuotes(argument) ? [value(argument)] : [Token(kind: .flag, text: argument)]
        }
        let name = String(argument[..<equals])
        guard !needsQuotes(name) else { return [value(argument)] }

        let flag = [Token(kind: .flag, text: name), Token(kind: .mark, text: "=")]
        let rest = String(argument[argument.index(after: equals)...])
        return rest.isEmpty ? flag : flag + [value(rest)]
    }

    private static func value(_ text: String) -> Token {
        needsQuotes(text) ? Token(kind: .quoted, text: quoted(text)) : Token(kind: .value, text: text)
    }

    /// A shell would not take it as one word, or would put something else in its place. A `~` is the home folder, as it is
    /// for CoCo.
    private static func needsQuotes(_ text: String) -> Bool {
        text.isEmpty || !text.unicodeScalars.allSatisfy(plain.contains)
    }

    private static func quoted(_ text: String) -> String {
        "'\(text.replacing("'", with: "'\\''"))'"
    }

    private static let plain = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_./:@%+,=~"))
}
#endif
