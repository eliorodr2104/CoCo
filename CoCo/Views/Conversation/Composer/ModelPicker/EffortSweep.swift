#if os(macOS)
import SwiftUI

/// Draws a word quiet while its level is not the chosen one, and in the level's ink once it is. A light goes over it on
/// the way, brighter and longer the more the level drives the model, and only then is there anything to draw.
struct EffortSweep: ViewModifier, Animatable {

    /// Around the word, for its glow.
    nonisolated private static let room: CGFloat = 10

    let quiet   : Color
    let ink     : Color
    let spark   : Color
    let strength: Double
    /// How much of the light reaches past the letters.
    let glow    : Double
    /// From 0, quiet, to 1, in the ink.
    var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let isSweeping = progress > 0 && progress < 1
        let shader     = { (size: CGSize) in
            ShaderLibrary.effortSweep(
                .float2(size),
                .float(Self.room),
                .float(progress),
                .float(strength),
                .float(glow),
                .color(quiet),
                .color(ink),
                .color(spark)
            )
        }

        return content
            .foregroundStyle(progress > 0 ? ink : quiet)
            .padding(Self.room)
            .visualEffect { content, proxy in
                content.layerEffect(
                    shader(proxy.size),
                    maxSampleOffset: CGSize(width: Self.room, height: Self.room),
                    isEnabled      : isSweeping
                )
            }
            .padding(-Self.room)
    }
}
#endif
