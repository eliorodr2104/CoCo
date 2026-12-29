#if os(macOS)
import SwiftUI

/// The way out of onboarding, as a function of the time. The light's horizon gathers into a drop over the
/// middle of the workspace's content, stretches, snaps and falls. Where it lands it opens into the
/// composer, and a wave from the composer's rim brings the app into focus, the welcome last.
/// Places are measured from the window's top left corner, times in seconds.
nonisolated struct OnboardingDeparture: Equatable, Sendable {

    let size    : CGSize
    /// The drop hangs over its middle and falls into it.
    let composer: CGRect
    /// The empty chat's welcome, when there is one.
    let welcome : CGRect?
    let scale   : CGFloat
    let isDark  : Bool

    // MARK: Time

    /// The line is drawn from its middle, while the screen goes out of focus.
    static let ignition = 0.0...0.22
    static let gathering = 0.2...0.48
    /// The drop hangs from the line by a neck that gets longer and thinner.
    static let stretching = 0.4...0.74
    static var snap: Double { stretching.upperBound }
    static let impact = 0.9
    /// What is written in the real composer comes up through the glass.
    static let clearing = 1.14...1.38
    static let rim  = 1.16...1.42
    static let wave = 1.36...1.94
    static let welcoming = 1.48...2.12
    static let duration = 2.14
    /// One swell of the line's light while time stands still, for as long as the workspace takes.
    static let pulse = 0.8

    /// The onboarding screen turns into the workspace while neither can be told from the other. Until the
    /// workspace's picture is there, time stops where this starts.
    static let turning = 0.66...0.98

    // MARK: Matter

    private static let cornerRadius: CGFloat = ComposerBox.cornerRadius
    private static let lineHeight  : CGFloat = 1.1

    /// The line runs well above where the drop is going to fall, or there would be no fall.
    var lineY: CGFloat {
        min(max(composer.midY - 330, size.height * 0.2), size.height * 0.42)
    }

    /// A drop as big in a big window as it looks in a small one, within reason.
    var dropRadius: CGFloat { min(max(size.height * 0.047, 30), 46) }

    /// How far the drop hangs below the line when the neck snaps.
    var reach: CGFloat { (composer.midY - lineY) * 0.5 }

    // MARK: Frame

    /// `waited` is how long time has stood still so far.
    func frame(at time: TimeInterval, waited: TimeInterval = 0) -> OnboardingDepartureFrame {
        var frame = OnboardingDepartureFrame()
        frame.view = SIMD4(Float(size.width), Float(size.height), Float(scale), isDark ? 1 : 0)

        let dusk = Self.ease(time, 0...0.34)
        let dawn = Self.ease(time, 0.8...1.3)
        frame.stage = SIMD4(
            Float(dusk),
            Float(1 - 0.04 * dusk),
            Float(1 - (isDark ? 0.22 : 0.08) * dusk * (1 - dawn)),
            Float(Self.ease(time, Self.turning))
        )
        frame.composer = Self.packed(composer)

        addDrop(to: &frame, at: time, waited: waited)
        addBox(to: &frame, at: time)

        let run = Self.ease(time, Self.rim)
        frame.content.z = Float(run)
        let front = Self.progress(time, Self.wave)
        // Quick off the rim and slower as it widens.
        frame.wave = SIMD4(
            time < Self.wave.lowerBound ? -1000 : Float((1 - pow(1 - front, 1.7)) * (farthest + 90)),
            Float(1 - 0.6 * front) * Float(1 - Self.ease(time, 1.78...Self.wave.upperBound)),
            Float(Self.ease(time, Self.rim.lowerBound...(Self.rim.lowerBound + 0.06)) * (1 - Self.ease(time, 1.38...1.54))),
            0
        )
        if let welcome {
            frame.text    = Self.packed(welcome)
            frame.forming = SIMD4(Float(Self.progress(time, Self.welcoming)), 44, 0, 0)
        }
        return frame
    }

    /// From the composer's edge to the farthest corner of the window.
    var farthest: CGFloat {
        hypot(max(composer.minX, size.width - composer.maxX), max(composer.minY, size.height - composer.maxY))
    }

    // MARK: Line, neck and drop

    private func addDrop(to frame: inout OnboardingDepartureFrame, at time: TimeInterval, waited: TimeInterval) {
        let radius  = dropRadius
        let drawn   = 1 - pow(1 - Self.progress(time, Self.ignition), 3)
        let gather  = Self.ease(time, Self.gathering)
        let stretch = Self.progress(time, Self.stretching)
        let since   = time - Self.snap
        // Gone into the box it opens a moment after it lands.
        let landing = CGFloat(1 - Self.ease(time, Self.impact...(Self.impact + 0.07)))
        guard landing > 0 else { return }

        // The line draws in and thickens. What the drop takes with it is missing from the line, and the
        // rest springs back up and is gone soon after the snap.
        let full   = size.width * 0.47
        let root   = radius * (1 - 0.62 * pow(stretch, 1.4)) * CGFloat(1 - Self.ease(time, Self.snap...(Self.snap + 0.13)))
        let length = Self.mix(full * drawn, max(root, 0.01), pow(gather, 0.8))
        let height = Self.mix(Self.lineHeight, max(root, 0.01), pow(gather, 2.4))
        let x      = Self.mix(size.width / 2, composer.midX, gather)
        let recoil = since > 0 ? -16 * sin(min(since / 0.13, 1) * .pi / 2) : 5 * stretch
        let y      = lineY + recoil
        frame.line = SIMD4(Float(x), Float(y), Float(length), Float(height))

        // Whatever the swell has come to when time goes on is gone once the line has gathered. Any more of
        // it and the light around the line would outshine the line.
        let swell = 0.15 * (1 - cos(2 * .pi * waited / Self.pulse)) * (1 - gather)
        let glow  = Self.ease(time, 0.02...0.2) * (1 - 0.55 * gather) * (1 + swell)
        frame.lineLight = SIMD4(
            Float(size.width * 0.04 * pow(length / full, 2)),
            Float(glow),
            since > 0 ? Float(exp(-pow(since / 0.055, 2))) : 0,
            0
        )
        frame.cut.w = Float(Self.mix(6, 16, gather))
        frame.bead.w = Float(gather)
        // How far glass bends grows with how much glass there is.
        frame.glass = SIMD4(0, Float(30 * gather), 0.22, 0)

        guard time > Self.stretching.lowerBound else { return }

        // Holds on, gives way, and falls. The speed it has at the snap is the one it falls on with.
        let power    = 1.9
        let hanging  = lineY + reach * pow(stretch, power)
        let speed    = reach * power / (Self.stretching.upperBound - Self.stretching.lowerBound)
        let fall     = Self.impact - Self.snap
        let left     = composer.midY - lineY - reach
        let gravity  = 2 * (left - speed * fall) / (fall * fall)
        let dropY    = since > 0
            ? min(lineY + reach + speed * since + gravity * since * since / 2, composer.midY)
            : hanging
        // Pulled long by the neck, thrown short by the snap, and long again with its speed.
        let pull     = since > 0
            ? 0.62 * exp(-13 * since) * cos(38 * since) + 0.3 * Self.ease(time, (Self.snap + 0.06)...Self.impact)
            : 0.62 * pow(stretch, 1.6)
        let mass     = radius * (0.3 + 0.7 * CGFloat(Self.ease(time, Self.stretching.lowerBound...(Self.snap - 0.1))))
        let width    = mass / sqrt(1 + pull)
        let tall     = mass * sqrt(1 + pull) * (1 + 0.1 * max(pull, 0))
        frame.drop = SIMD4(Float(composer.midX), Float(dropY), Float(width * landing), Float(tall * landing))

        let top    = y
        let bottom = dropY - tall * 0.55
        let waist  = top + (bottom - top) * 0.44
        // Both ends whip back into what they hang from.
        let up     = since > 0 ? CGFloat(1 - pow(1 - min(since / 0.075, 1), 2)) : 0
        let down   = since > 0 ? CGFloat(1 - pow(1 - min(since / 0.06, 1), 2)) : 0
        let snapped = lineY + reach * 0.4
        frame.neck = SIMD4(Float(composer.midX), Float(top), Float(bottom), Float(13 * (1 - 0.35 * stretch) * (1 - up * 0.7)))
        frame.cut  = SIMD4(
            Float(since > 0 ? Self.mix(snapped, top, up) : waist),
            Float(since > 0 ? Self.mix(snapped, bottom, down) : waist),
            Float(since > 0 ? 0 : 15 * pow(1 - stretch, 1.35)),
            frame.cut.w
        )

        if since > 0 {
            // Slower than the drop, so it can be seen on its own before it goes the same way.
            let beadY = snapped + speed * 0.5 * since + gravity * 0.62 * since * since / 2
            let size  = 3.4 * Self.ease(time, Self.snap...(Self.snap + 0.03)) * landing
            frame.bead = SIMD4(Float(composer.midX), Float(beadY), Float(size), 1)
        }
    }

    // MARK: Composer

    /// The drop opens into the composer, to both sides at once and a little past them.
    private func addBox(to frame: inout OnboardingDepartureFrame, at time: TimeInterval) {
        guard time >= Self.impact else { return }

        // No bigger than the drop, which is still around it.
        let radius = dropRadius * 0.8
        func edge(_ from: CGFloat, _ to: CGFloat, opens: Double, bounce: Double) -> CGFloat {
            let open = Spring(duration: opens, bounce: bounce).value(target: 1.0, time: time - Self.impact)
            // Exactly in place before what is in it can be read.
            return Self.mix(from + (to - from) * open, to, Self.ease(time, 1.2...1.36))
        }
        let left   = edge(composer.midX - radius, composer.minX, opens: 0.3, bounce: 0.2)
        let right  = edge(composer.midX + radius, composer.maxX, opens: 0.3, bounce: 0.2)
        let top    = edge(composer.midY - radius, composer.minY, opens: 0.26, bounce: 0.34)
        let bottom = edge(composer.midY + radius, composer.maxY, opens: 0.26, bounce: 0.34)
        let box    = CGRect(x: left, y: top, width: max(right - left, 1), height: max(bottom - top, 1))
        frame.box  = Self.packed(box)

        let since  = time - Self.impact
        let clear  = Self.ease(time, Self.clearing)
        frame.glass = SIMD4(
            Float(min(Self.cornerRadius + 5 * exp(-9 * since), min(box.width, box.height) / 2)),
            Float(34 * (1 - clear)),
            0.24,
            Float(exp(-5 * since))
        )
        frame.ripple  = SIMD4(Float(composer.midX), Float(composer.midY), Float(since * 900), 0)
        frame.cut.w   = 16
        frame.bead.w  = Float(1 - clear)
        frame.content = SIMD4(Float(clear), Float(1 - Self.ease(time, 1.12...1.34)), 0, 0)
    }

    // MARK: Curves

    static func progress(_ time: Double, _ range: ClosedRange<Double>) -> Double {
        min(max((time - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }

    static func ease(_ time: Double, _ range: ClosedRange<Double>) -> Double {
        let progress = progress(time, range)
        return progress * progress * (3 - 2 * progress)
    }

    private static func mix(_ from: CGFloat, _ to: CGFloat, _ part: Double) -> CGFloat {
        from + (to - from) * part
    }

    private static func packed(_ rect: CGRect) -> SIMD4<Float> {
        SIMD4(Float(rect.midX), Float(rect.midY), Float(rect.width / 2), Float(rect.height / 2))
    }
}
#endif
