#if os(macOS)
import SwiftUI

/// ComposerGlassContainer encloses the composer box and any popup presented above it in a single
/// `GlassEffectContainer` so macOS 26 Liquid Glass blends overlapping surfaces into one shape.
struct ComposerGlassContainer<Content: View>: View {

    /// Distance inside which the composer and popup glass surfaces blend. A drop leaving the
    /// composer stretches a liquid neck until it is this far away; it stays below the popup's
    /// floating gap, so an open popup never fuses with the composer.
    static var glassSpacing: CGFloat { 12 }

    @ViewBuilder
    let content: () -> Content

    var body: some View {
        if #available(macOS 26, *), !MotionPreferences.reducesTransparency {
            GlassEffectContainer(spacing: Self.glassSpacing) {
                content()
            }
        } else {
            content()
        }
    }
}
#endif
