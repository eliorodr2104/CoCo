import SwiftUI

extension Color {

    /// The colour for small text: system status colours are too light for it on a light surface.
    func legible(in colorScheme: ColorScheme) -> Color {
        colorScheme == .light ? mix(with: .black, by: 0.3) : self
    }
}
