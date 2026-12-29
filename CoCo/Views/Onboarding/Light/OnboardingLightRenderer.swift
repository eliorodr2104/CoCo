#if os(macOS)
import Metal
import SwiftUI

/// Draws one frame of the ambient light with the `onboardingLight` shader. SwiftUI interpolates
/// the pose, drift and landing here, in a view with nothing else to update.
struct OnboardingLightRenderer: View, Animatable {

    var pose  : OnboardingLightPose
    var drift : Double
    let time  : Double
    /// How far above its pose the light still is while it comes down with the horizon.
    let offset: CGFloat
    /// Cancels `offset` as it goes from `0` to `1`, when the arrival is skipped.
    var landed: CGFloat
    /// How much of a light that stands still shows; nil for one that never fades.
    var strength: Double?

    @Environment(\.colorScheme)
    private var colorScheme

    private static let supportsShaders = MTLCreateSystemDefaultDevice() != nil

    var animatableData: AnimatablePair<OnboardingLightPose.AnimatableValues, AnimatablePair<Double, CGFloat>> {
        get { AnimatablePair(pose.animatableValues, AnimatablePair(drift, landed)) }
        set {
            pose.animatableValues = newValue.first
            drift                 = newValue.second.first
            landed                = newValue.second.second
        }
    }

    var body: some View {
        GeometryReader { proxy in
            Group {
                if let strength {
                    // A group fades as the picture it already is. Without it, or by its intensity, the light would be
                    // drawn again at every step, and the main thread waits for that.
                    light(size: proxy.size)
                        .geometryGroup()
                        .opacity(strength)
                } else {
                    light(size: proxy.size)
                }
            }
            // Added to a dark ground, laid over a light one as thin ink.
            .blendMode(colorScheme == .dark ? .plusLighter : .normal)
        }
    }

    @ViewBuilder
    private func light(size: CGSize) -> some View {
        if Self.supportsShaders {
            Rectangle()
                .fill(shader)
        } else {
            meshFallback(size: size)
        }
    }

    private var shader: Shader {
        let offset = offset * (1 - landed)
        var shader = ShaderLibrary.onboardingLight(
            .float2(CGPoint(x: pose.center.x, y: pose.center.y + offset)),
            .float(pose.radius),
            .float(pose.horizon),
            .float(pose.intensity),
            .float(min(-offset / 220, 1)),
            .float(drift),
            .float(time),
            .color(Color("OnboardingLight"))
        )
        // A wide, faint gradient over near-black bands without it.
        shader.dithersColor = true
        return shader
    }

    /// Static stand-in for a Mac without a Metal device, such as some virtual machines.
    private func meshFallback(size: CGSize) -> some View {
        let light = Color("OnboardingLight").opacity(pose.intensity)
        let x = Float(min(max(pose.center.x / max(size.width, 1), 0.1), 0.9))
        let y = Float(min(max(pose.center.y / max(size.height, 1), 0.1), 0.9))

        return MeshGradient(
            width : 3,
            height: 3,
            points: [
                [0, 0], [x, 0], [1, 0],
                [0, y], [x, y], [1, y],
                [0, 1], [x, 1], [1, 1],
            ],
            colors: [
                .clear, .clear, .clear,
                .clear, light, .clear,
                .clear, .clear, .clear,
            ]
        )
    }
}
#endif
