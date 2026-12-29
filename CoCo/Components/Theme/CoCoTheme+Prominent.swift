import SwiftUI

nonisolated extension CoCoTheme {

    /// The accent as the ground of words, and the words on it. White where the accent takes it with no more than a shade
    /// of black in it, and black on the ones that are too bright for that.
    func prominent(in colorScheme: ColorScheme) -> (fill: Color, ink: Color) {
        var environment = EnvironmentValues()
        environment.colorScheme = colorScheme

        let accent = Color(accentColorName)
        let white  = Color.white.resolve(in: environment)
        for shade in stride(from: 0, through: 0.2, by: 0.05) {
            let fill = accent.mix(with: .black, by: shade)
            if white.contrast(with: fill.resolve(in: environment)) >= 4.5 { return (fill, .white) }
        }
        return (accent, .black)
    }
}
