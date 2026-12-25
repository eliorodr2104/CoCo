import Foundation

/// Takes what is or looks like a secret out of words that come from an agent or a server, before anyone sees or keeps them.
nonisolated enum SecretRedaction {

    static let mark = "[hidden]"
    /// The most characters of a line that is shown.
    static let shownLength = 240

    /// `text` in one short line. When in doubt a word is hidden: an error is still understood without it.
    static func line(
        _ text        : String,
        hiding secrets: [String] = []
    ) -> String {
        // Not a word is read of what is far behind the part shown. The last one may be cut, and look harmless.
        var line = text
        if text.utf8.count > 4_000 {
            line = String(text.prefix(1_000))
            line = String(line[..<(line.lastIndex(where: \.isWhitespace) ?? line.startIndex)])
        }
        // The longest first, as one may be a part of another.
        for secret in Set(secrets).sorted(by: { $0.count > $1.count }) where secret.count >= 6 {
            line = line.replacingOccurrences(of: secret, with: mark)
        }
        line = line
            .replacing(/\u{1B}\[[0-9;?]*[ -\/]*[@-~]/, with: "")
            .replacing(/\s+/, with: " ")
            // A name and a password in an address, and all that is asked of it.
            .replacing(/:\/\/[^\/\s@]+@/, with: "://\(mark)@")
            .replacing(/(https?:\/\/[^\s?#]+)[?#][^\s"']+/) { "\($0.1)?\(mark)" }
            .replacing(/(?i)\b(bearer|basic)\s+[^\s"',;]+/) { "\($0.1) \(mark)" }
            .replacing(/(?i)((?:^|\s)--?[\w-]*(?:key|token|secret|passw(?:or)?d|auth|credential)[\w-]*)[= ]("[^"]*"|'[^']*'|\S+)/) { "\($0.1) \(mark)" }
            .replacing(/(?i)([\w-]*(?:api[_-]?key|token|secret|passw(?:or)?d|authorization|credential|cookie)[\w-]*["']?\s*[:=]\s*)(?!(?:bearer|basic) )("[^"]*"|'[^']*'|[^\s,;}]+)/) { "\($0.1)\(mark)" }
            .replacing(/\b(?:(?:sk|pk|rk)[-_]|(?:glpat|xox[a-z])-|(?:gh[a-z]|github_pat|hf|npm|lin_api)_|AKIA|ASIA|AIza|ya29|eyJ)[\w.\/+=-]{8,}/, with: mark)
            // Long and of letters and digits: no word of any language.
            .replacing(/[A-Za-z0-9_+=-]{32,}/) { match in
                match.0.contains(where: \.isNumber) && match.0.contains(where: \.isLetter) ? mark : String(match.0)
            }
            .trimmingCharacters(in: .whitespaces)
        return line.count > shownLength ? line.prefix(shownLength) + "…" : line
    }
}
