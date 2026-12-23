#if os(macOS)
import SwiftUI

/// ComposerGlassContainer encloses the composer's body, the scroll pill and the flying bubble in a
/// single `GlassEffectContainer` so macOS 26 Liquid Glass blends overlapping surfaces into one shape.
struct ComposerGlassContainer<Content: View>: View {

    /// Distance inside which glass surfaces blend. A drop leaving the composer stretches a liquid neck
    /// until it is this far away; the scroll pill floats just outside it.
    static var glassSpacing: CGFloat { 12 }

    @ViewBuilder
    let content: () -> Content

    // Also with Reduce Transparency on, when nothing in it is glass: leaving the container would
    // rebuild the composer and drop its focus.
    var body: some View {
        GlassEffectContainer(spacing: Self.glassSpacing) {
            content()
        }
    }
}
#endif
