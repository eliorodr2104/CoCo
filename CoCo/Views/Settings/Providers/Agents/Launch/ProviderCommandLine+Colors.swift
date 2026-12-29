#if os(macOS)
import SwiftUI

nonisolated extension ProviderCommandLine {

    /// `words` in the colours code has elsewhere in CoCo.
    static func highlighted(
        _ words       : [[Token]],
        in colorScheme: ColorScheme,
        on theme      : CoCoTheme
    ) -> AttributedString {
        var line = AttributedString()
        for (index, word) in words.enumerated() {
            if index > 0 { line += AttributedString(" ") }
            for token in word {
                var part = AttributedString(token.text)
                part.foregroundColor = color(of: token.kind, in: colorScheme, on: theme)
                if token.kind == .executable { part.inlinePresentationIntent = .stronglyEmphasized }
                line += part
            }
        }
        return line
    }

    static func color(
        of kind       : Token.Kind,
        in colorScheme: ColorScheme,
        on theme      : CoCoTheme
    ) -> Color {
        let syntax: CodeToken.Kind
        switch kind {
        case .value:         return .primary
        case .folder, .mark: return SettingsInk.quiet
        case .executable:    syntax = .keyword
        case .flag:          syntax = .type
        case .quoted:        syntax = .string
        }
        return ProviderSurface.word(Color(nsColor: TranscriptColors.syntax(syntax)), in: colorScheme, on: theme)
    }
}
#endif
