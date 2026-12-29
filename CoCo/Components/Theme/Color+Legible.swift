import SwiftUI

nonisolated extension Color {

    /// What WCAG asks of small text.
    static let textContrast = 4.5

    /// This colour as small text on `theme`'s grounds: itself where it can be read, or moved toward white or black,
    /// in its own hue, only as far as it takes. `tint` is how much of the colour itself is laid under the text, and
    /// `glass` how much of that white or black is over the grounds. What is no text can do with less `contrast`.
    func legible(
        in colorScheme: ColorScheme,
        on theme      : CoCoTheme,
        tint          : Double = 0,
        glass         : Double = 0,
        contrast      : Double = textContrast
    ) -> Color {
        var environment = EnvironmentValues()
        environment.colorScheme = colorScheme

        let pole: Color = colorScheme == .dark ? .white : .black
        let fill    = resolve(in: environment)
        let veil    = pole.resolve(in: environment)
        let grounds = [theme.surfaceColorName, theme.groundColorName].map { name in
            fill.over(veil.over(Color(name).resolve(in: environment), opacity: glass), opacity: tint)
        }
        for step in 0 ..< 20 {
            let candidate = step == 0 ? self : mix(with: pole, by: Double(step) / 20)
            let ink       = candidate.resolve(in: environment)
            if grounds.allSatisfy({ ink.over($0).contrast(with: $0) >= contrast }) {
                return candidate
            }
        }
        return pole
    }
}
