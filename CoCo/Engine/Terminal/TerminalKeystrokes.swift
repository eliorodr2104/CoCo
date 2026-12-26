import Foundation

/// What to type to put a command on a shell's line.
nonisolated enum TerminalKeystrokes {

    static let interrupt: [UInt8] = [0x03]

    /// As a paste where the shell takes one, so it expands no abbreviation, completes nothing at a tab and closes no
    /// bracket. Return, not a line feed, is what runs it.
    ///
    /// The command may come from an agent. Without its control characters it cannot end the paste early, and a command
    /// that is not to be run cannot run itself with a line break. Without the marks that turn the direction of the text,
    /// what the person sees is what runs.
    static func typing(
        _ command  : String,
        execute    : Bool,
        isBracketed: Bool
    ) -> String {
        let text = String(String.UnicodeScalarView(
            command
                .replacing("\r\n", with: "\n")
                .replacing("\r", with: "\n")
                .unicodeScalars
                .filter {
                    $0 == "\n" || $0 == "\t"
                        || $0.properties.generalCategory != .control && !$0.properties.isBidiControl
                }
        )).trimmingCharacters(in: .newlines)
        let enter = execute ? "\r" : ""
        if isBracketed {
            return "\u{1B}[200~\(text)\u{1B}[201~\(enter)"
        }
        return text
            .replacing("\t", with: " ")
            .replacing("\n", with: execute ? "\r" : " ") + enter
    }
}
