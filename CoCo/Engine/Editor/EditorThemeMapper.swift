#if os(macOS)
import SwiftUI

/// The editor's colours for each of CoCo's themes, light and dark.
///
/// Code has the very ones it has in the chat, so a file looks like the block an agent showed of it. What is laid under
/// some of it leaves each of them readable.
nonisolated enum EditorThemeMapper {

    /// What code has to keep where it is selected. Plain text keeps what any small text does.
    private static let selectedContrast = 3.5

    static func palette(
        for theme : CoCoTheme,
        appearance: ColorScheme
    ) -> EditorPalette {
        var environment = EnvironmentValues()
        environment.colorScheme = appearance

        let ground = Color(theme.groundColorName).resolve(in: environment)
        let accent = Color(theme.accentColorName).resolve(in: environment)
        let text   = Color.primary.resolve(in: environment)
        let syntax = Dictionary(uniqueKeysWithValues: CodeToken.Kind.allCases.map {
            ($0, Color(nsColor: TranscriptColors.syntax($0)).resolve(in: environment))
        })
        func isRead(on fill: Color.Resolved, _ contrast: Double) -> Bool {
            text.over(fill).contrast(with: fill) >= Color.textContrast && syntax.values.allSatisfy { $0.contrast(with: fill) >= contrast }
        }

        let shade = text.over(ground, opacity: 0.06)
        let shine = (appearance == .dark ? Color.black : .white).resolve(in: environment).over(ground, opacity: 0.5)
        return EditorPalette(
            text       : text,
            ground     : ground,
            caret      : accent,
            // A little more of the text's own colour, or less where that leaves too little of another's.
            currentLine: isRead(on: shade, Color.textContrast) ? shade : shine,
            // A quarter of the accent, or as much as the code on it allows.
            selection  : stride(from: 0.25, to: 0, by: -0.01).lazy
                .map { accent.over(ground, opacity: $0) }
                .first { isRead(on: $0, selectedContrast) } ?? ground,
            syntax     : syntax
        )
    }
}
#endif
