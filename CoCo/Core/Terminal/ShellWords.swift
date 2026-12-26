import Foundation

/// Writes a word so that any shell reads back the same one, whatever it has in it.
nonisolated enum ShellWords {

    private static let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-./+@:,")

    /// `word` as it is written on a command line, or `nil` when it could not be shown and run as the same thing: when it
    /// is empty, would be taken for an option, or has a line break or another character that cannot be seen.
    ///
    /// Single quotes are not the same everywhere: `fish` reads a backslash in them and `tcsh` a `!`. So those go outside,
    /// each behind a backslash of its own, along with the quote itself.
    static func quoted(_ word: String) -> String? {
        guard !word.isEmpty, !word.hasPrefix("-"), word.unicodeScalars.allSatisfy(isVisible) else { return nil }
        guard !word.unicodeScalars.allSatisfy(plain.contains) else { return word }

        // By scalar: a quote with an accent on it is another character, and to the shell still a quote.
        return "'" + word.unicodeScalars.map { ["'", "\\", "!"].contains($0) ? "'\\\($0)'" : String($0) }.joined() + "'"
    }

    /// Not the control characters, line breaks nor those that only change how the others are shown.
    private static func isVisible(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .unassigned: false
        default: true
        }
    }
}
