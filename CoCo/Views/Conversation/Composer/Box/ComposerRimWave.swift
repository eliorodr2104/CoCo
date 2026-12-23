#if os(macOS)
import SwiftUI

/// The light on the composer's rim. A wave runs from the send button when a message leaves; an arc
/// breathes beside Stop while the answer comes, and each tool sends a short run through it; a warm line
/// stands all around while the agent waits for a permission.
///
/// The app draws frames only while something runs. With no light to show there is no view at all.
struct ComposerRimWave: View {

    /// One run of light along the rim.
    private struct Run {

        var strength = 1.0
        var duration = 0.42
        /// How far it goes, or past the far side.
        var reach   : CGFloat?
        var isWarm   = false

        static let send   = Run()
        /// An answer that is over, or a message the glass took in.
        static let pulse  = Run(strength: 0.3)
        static let tool   = Run(strength: 0.9, duration: 0.6, reach: 330)
        static let asking = Run(duration: 0.8, isWarm: true)
    }

    let shape: ComposerBodyShape
    let rim  : ComposerRim

    @State
    private var run: Run?

    /// How far the run has gone: 0 before it leaves, 1 once it is over.
    @State
    private var progress: CGFloat = 1

    /// Told apart from the run before it, which may still be going.
    @State
    private var runs = 0

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.colorScheme)
    private var colorScheme

    /// The agent is waiting for the person: only the warm light stays.
    private var showsArc: Bool {
        rim.isLit && !rim.isAsking
    }

    var body: some View {
        let isDark = colorScheme == .dark

        ZStack {
            if showsArc {
                ComposerBreath(
                    isActive: appearsActive && !reducesMotion,
                    light   : RimOutline(shape: shape, light: halo(isDark ? 0.8 : 0.5), edge: 0.45)
                )
                .transition(.opacity)
            }
            if let run, !run.isWarm {
                wave(run)
                    .blendMode(isDark ? .plusLighter : .normal)
            }
            if rim.isAsking {
                RimOutline(shape: shape, light: Self.warmth.opacity(isDark ? 0.62 : 0.8), edge: 0.5)
                    .transition(.opacity)
            }
            if let run, run.isWarm {
                Self.warmth.mask {
                    wave(run)
                }
                .brightness(isDark ? 0.15 : 0)
            }
        }
        .animation(.easeOut(duration: 0.3), value: showsArc)
        .animation(.easeOut(duration: 0.4), value: rim.isAsking)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: rim.sends) {
            start(.send)
        }
        .onChange(of: rim.intakes) {
            start(.pulse)
        }
        .onChange(of: rim.tools) {
            // Tools can come in bursts, and one run tells them all.
            if run == nil, !rim.isAsking {
                start(.tool)
            }
        }
        .onChange(of: rim.isAsking) {
            if rim.isAsking {
                start(.asking)
            }
        }
        .onChange(of: rim.isLit) {
            if !rim.isLit {
                start(.pulse)
            }
        }
    }

    /// The colour of a thread that waits, as in the sidebar.
    private static let warmth = Color.orange

    private func start(_ next: Run) {
        guard !reducesMotion else { return }

        runs     += 1
        let id    = runs
        run       = next
        progress  = 0
        withAnimation(
            .timingCurve(0.3, 0.1, 0.4, 1, duration: next.duration),
            completionCriteria: .logicallyComplete
        ) {
            progress = 1
        } completion: {
            guard id == runs else { return }

            run = nil
        }
    }

    private func wave(_ run: Run) -> some View {
        Wave(
            progress: progress,
            strength: run.strength,
            reach   : run.reach,
            shape   : shape,
            tone    : colorScheme == .dark || run.isWarm ? 1 : 0.16
        )
        .id(runs)
    }

    /// Light standing beside the button.
    private func halo(_ strength: Double) -> ComposerGlow {
        Self.glow(
            at  : stride(from: 0, through: 200, by: 8).map { $0 },
            tone: colorScheme == .dark ? 1 : 0.16
        ) { distance in
            SIMD3(repeating: exp(-pow(distance / 74, 2)) * strength)
        }
    }

    private static func glow(
        at places: [CGFloat],
        tone     : Double,
        _ light  : @escaping (CGFloat) -> SIMD3<Double>
    ) -> ComposerGlow {
        ComposerGlow(
            corner: .bottomTrailing,
            x     : ComposerBox.rowInset + ComposerBar.circleSide / 2,
            rise  : ComposerBox.rowInset + ComposerBox.controlHeight / 2,
            places: places,
            tone  : tone,
            light : light
        )
    }

    /// `light` seen on the outline, and fainter in the glass behind it.
    private struct RimOutline<Light: View>: View {

        let shape: ComposerBodyShape
        let light: Light
        let edge : Double

        var body: some View {
            ZStack {
                light
                    .opacity(edge)
                    .mask {
                        shape
                            .strokeBorder(.black, lineWidth: 5)
                            .blur(radius: 3)
                    }
                light.mask {
                    shape.strokeBorder(.black, lineWidth: 1.5)
                }
            }
        }
    }

    private struct Wave: View, Animatable {

        var progress: CGFloat

        let strength: Double
        let reach   : CGFloat?
        let shape   : ComposerBodyShape
        let tone    : Double

        nonisolated var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        var body: some View {
            // The width changes with the window alone, never while the wave runs.
            GeometryReader { proxy in
                // Past the far side, tail included. It thins out on the way.
                let reach = reach ?? proxy.size.width + 150
                RimOutline(
                    shape: shape,
                    light: light(at: reach * progress, strength * (1 - pow(progress, 3))),
                    edge : 0.5
                )
            }
        }

        /// Light that has run `front` points: sharp ahead, a long tail behind. Its red, green and blue
        /// part a little, like the onboarding's light through glass.
        private func light(
            at front  : CGFloat,
            _ strength: Double
        ) -> ComposerGlow {
            let places = [0] + stride(from: front - 160, through: front + 32, by: 4).filter { $0 > 0 }
            return ComposerRimWave.glow(at: places, tone: tone) { distance in
                func light(_ shift: CGFloat) -> Double {
                    let behind = front + shift - distance
                    return exp(-pow(behind / (behind > 0 ? 64 : 9), 2)) * strength
                }
                return SIMD3(light(4.5), light(0), light(-4.5))
            }
        }
    }
}
#endif
