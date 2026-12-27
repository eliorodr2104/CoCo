#if os(macOS)
import AppKit
import SwiftUI

/// One line of words that change in place: every letter turns into the next one, with the app's `MetalBlurText`.
struct ProviderMorphText: View {

    /// The room `MetalBlurText` keeps around its letters, which a line of text does not have.
    private static let bleed: CGFloat = 3

    let text : String
    let size : CGFloat
    var weight    = NSFont.Weight.regular
    var color     = Color.primary
    var fillsWidth = false

    var body: some View {
        MetalBlurText(
            text,
            font      : .systemFont(ofSize: size, weight: weight),
            textColor : color,
            duration  : 0.45,
            fillsWidth: fillsWidth
        )
        .padding(.vertical, -Self.bleed)
        .padding(.trailing, -2 * Self.bleed)
        // Clicks are for what it is a part of.
        .allowsHitTesting(false)
    }
}
#endif
