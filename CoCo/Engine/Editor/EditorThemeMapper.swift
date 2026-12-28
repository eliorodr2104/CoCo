#if os(macOS)
import SwiftUI

/// The editor's colours for each of CoCo's themes, light and dark.
///
/// Code has the very ones it has in the chat, so a file looks like the block an agent showed of it. What is laid under
/// some of it leaves each of them readable.
nonisolated enum EditorThemeMapper {

    /// What code has to keep where it is selected. Plain text keeps what any small text does.
    private static let selectedContrast = 3.5

    /// How much of an agent's own color is in the end of its light, so that all of them still go with the theme.
    private static let agentShare = 0.5

    /// What the line around what an agent wrote has to be seen by.
    private static let edgeContrast = 3.0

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
            Self.isRead(text, syntax, on: fill, contrast)
        }

        let shade = Color.primary.opacity(0.06).resolve(in: environment)
        let shine = (appearance == .dark ? Color.black : .white).opacity(0.5).resolve(in: environment)
        return EditorPalette(
            text       : text,
            ground     : ground,
            caret      : accent,
            // A little more of the text's own colour, or less where that leaves too little of another's.
            currentLine: isRead(on: shade.over(ground), Color.textContrast) ? shade : shine,
            // A quarter of the accent, or as much as the code on it allows.
            selection  : stride(from: 0.25, to: 0, by: -0.01).lazy
                .map { accent.over(ground, opacity: $0) }
                .first { isRead(on: $0, selectedContrast) } ?? ground,
            syntax     : syntax
        )
    }

    /// The colors of an agent's light: from the theme's accent to some of its own, or the accent alone where nobody knows
    /// who it is. Each can be seen on the theme's ground, for which some agents' own has to be a little darker or lighter.
    static func light(
        of provider: ModelProvider?,
        for theme  : CoCoTheme,
        appearance : ColorScheme
    ) -> [Color.Resolved] {
        var environment = EnvironmentValues()
        environment.colorScheme = appearance

        let accent = Color(theme.accentColorName)
        guard let provider else { return Array(repeating: accent.resolve(in: environment), count: 5) }

        let ground = Color(theme.groundColorName).resolve(in: environment)
        let pole   = appearance == .dark ? Color.white : .black
        func light(_ shade: Double) -> [Color.Resolved] {
            let own = tint(of: provider).mix(with: pole, by: shade, in: .perceptual)
            return (0...4).map { accent.mix(with: own, by: agentShare * Double($0) / 4, in: .perceptual).resolve(in: environment) }
        }
        return stride(from: 0, to: 1, by: 0.1).lazy
            .map(light)
            .first { $0.allSatisfy { $0.contrast(with: ground) >= edgeContrast } } ?? light(0)
    }

    /// The light around lines `provider` has just written. Behind the code it is as strong as that allows, on the ground and
    /// in the line of the caret. On some themes that takes a little white or black under it first. What is selected covers it.
    static func glow(
        of provider: ModelProvider?,
        for theme  : CoCoTheme,
        appearance : ColorScheme
    ) -> EditorGlow {
        let palette = palette(for: theme, appearance: appearance)
        let colors  = light(of: provider, for: theme, appearance: appearance)
        let pole: Float = appearance == .dark ? 0 : 1
        for tint in stride(from: 0.16, to: 0.03, by: -0.02) {
            for shine in stride(from: 0, to: 0.65, by: 0.1) {
                // One color for the two that are laid one over the other.
                let opacity = 1 - (1 - tint) * (1 - shine)
                let share   = Float(tint / opacity)
                let fill    = colors.map { color in
                    Color.Resolved(
                        red    : color.red * share + pole * (1 - share),
                        green  : color.green * share + pole * (1 - share),
                        blue   : color.blue * share + pole * (1 - share),
                        opacity: Float(opacity)
                    )
                }
                let isRead = fill.map { $0.over(palette.ground) }.allSatisfy { lit in
                    [lit, palette.currentLine.over(lit)].allSatisfy { isRead(palette.text, palette.syntax, on: $0, Color.textContrast) }
                }
                if isRead { return EditorGlow(edge: colors, fill: fill) }
            }
        }
        return EditorGlow(edge: colors, fill: [])
    }

    private static func isRead(
        _ text  : Color.Resolved,
        _ syntax: [CodeToken.Kind: Color.Resolved],
        on fill : Color.Resolved,
        _ contrast: Double
    ) -> Bool {
        text.over(fill).contrast(with: fill) >= Color.textContrast && syntax.values.allSatisfy { $0.contrast(with: fill) >= contrast }
    }

    /// What tells an agent from the others at a glance, close to what it is known by.
    private static func tint(of provider: ModelProvider) -> Color {
        switch provider {
        case .claudeCode : Color(red: 0.85, green: 0.47, blue: 0.34)
        case .codex      : Color(red: 0.06, green: 0.64, blue: 0.50)
        case .antigravity: Color(red: 0.19, green: 0.53, blue: 1.00)
        case .openCode   : Color(red: 0.65, green: 0.75, blue: 0.24)
        case .mistral    : Color(red: 1.00, green: 0.62, blue: 0.10)
        case .kimi       : Color(red: 0.36, green: 0.37, blue: 0.94)
        case .openAIAPI  : Color(red: 0.12, green: 0.78, blue: 0.68)
        case .anthropic  : Color(red: 0.80, green: 0.36, blue: 0.42)
        case .gemini     : Color(red: 0.57, green: 0.41, blue: 0.90)
        case .openRouter : Color(red: 0.49, green: 0.62, blue: 0.98)
        case .ollama     : Color(red: 0.64, green: 0.62, blue: 0.58)
        case .cliProxy   : Color(red: 0.13, green: 0.76, blue: 0.86)
        case .customAPI  : Color(red: 0.84, green: 0.25, blue: 0.62)
        }
    }
}
#endif
