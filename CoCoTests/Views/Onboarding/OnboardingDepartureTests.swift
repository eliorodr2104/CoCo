#if os(macOS)
import CoreGraphics
import simd
import Testing
@testable import CoCo

struct OnboardingDepartureTests {

    private nonisolated static let departures = [
        // Wide, with a sidebar.
        OnboardingDeparture(
            size: CGSize(width: 1120, height: 760), composer: CGRect(x: 376, y: 654, width: 616, height: 86), welcome: CGRect(x: 520, y: 300, width: 330, height: 80),
            scale: 2, isDark: true
        ),
        // The smallest window, light.
        OnboardingDeparture(
            size: CGSize(width: 680, height: 600), composer: CGRect(x: 224, y: 494, width: 432, height: 86), welcome: nil, scale: 1, isDark: false
        ),
        // Very big.
        OnboardingDeparture(
            size: CGSize(width: 2560, height: 1440), composer: CGRect(x: 1080, y: 1334, width: 616, height: 86), welcome: CGRect(x: 1220, y: 640, width: 330, height: 80),
            scale: 2, isDark: true
        ),
    ]

    private nonisolated static let moments = Array(stride(from: 0.0, through: OnboardingDeparture.duration, by: 1.0 / 120))

    @Test("It starts on the onboarding screen as it is", arguments: departures)
    func beginning(departure: OnboardingDeparture) {
        let frame = departure.frame(at: 0)
        #expect(frame.stage == SIMD4(0, 1, 1, 0))
        #expect(frame.lineLight.y == 0 && frame.drop.z == 0 && frame.box.z == 0 && frame.wave.z == 0)
    }

    @Test("It ends on the workspace as it is: nothing drawn over it and nothing out of focus", arguments: departures)
    func ending(departure: OnboardingDeparture) {
        let frame = departure.frame(at: OnboardingDeparture.duration)
        #expect(frame.stage.y == 0.96 && frame.stage.z == 1 && frame.stage.w == 1)
        // Past the last corner, and with no strength left.
        #expect(CGFloat(frame.wave.x) >= departure.farthest + 40)
        #expect(frame.wave.y == 0 && frame.wave.z == 0)
        // The box is the composer, showing nothing but what is in it, sharp and unbent.
        #expect(frame.box == frame.composer)
        #expect(frame.content.x == 1 && frame.content.y == 0)
        #expect(frame.glass.y == 0 && frame.bead.w == 0)
        #expect(frame.line.w == 0 && frame.drop.z == 0)
        #expect(departure.welcome == nil || frame.forming.x == 1)
    }

    @Test("The box is exactly the composer before what is written in it can be read", arguments: departures)
    func handover(departure: OnboardingDeparture) {
        for time in Self.moments where departure.frame(at: time).content.x > 0.97 {
            let frame = departure.frame(at: time)
            #expect(abs(frame.box - frame.composer).max() < 0.5)
        }
    }

    @Test("The neck gets thinner until it snaps, and nothing holds the drop from then on", arguments: departures)
    func snapping(departure: OnboardingDeparture) {
        let snap    = OnboardingDeparture.snap
        let hanging = Self.moments.filter { $0 > OnboardingDeparture.stretching.lowerBound && $0 < snap }
        let waists  = hanging.map { departure.frame(at: $0).cut.z }
        #expect(zip(waists, waists.dropFirst()).allSatisfy { $0 > $1 })
        #expect(hanging.map { departure.frame(at: $0) }.allSatisfy { $0.cut.x == $0.cut.y })

        let falling = departure.frame(at: snap + 0.05)
        #expect(falling.cut.z == 0)
        #expect(falling.cut.y - falling.cut.x > 40)
        #expect(falling.bead.z > 0)
    }

    @Test("The drop only ever goes down, without a jump, and lands where it should", arguments: departures)
    func falling(departure: OnboardingDeparture) {
        let times   = Self.moments.filter { $0 > OnboardingDeparture.stretching.lowerBound && $0 < OnboardingDeparture.impact }
        let heights = times.map { departure.frame(at: $0).drop.y }
        #expect(zip(heights, heights.dropFirst()).allSatisfy { $0 <= $1 })
        // A step no bigger than the fastest it ever falls.
        let longest = zip(heights, heights.dropFirst()).map { $1 - $0 }.max() ?? 0
        #expect(CGFloat(longest) < departure.composer.midY * 0.06)
        #expect(abs(CGFloat(departure.frame(at: OnboardingDeparture.impact).drop.y) - departure.composer.midY) < 1)
        #expect(departure.lineY > 0 && departure.lineY < departure.composer.minY)
    }

    @Test("From the moment it hangs, everything is centred on the composer, whatever the sidebar", arguments: departures)
    func centring(departure: OnboardingDeparture) {
        let middle = Float(departure.composer.midX)
        #expect(abs(departure.frame(at: OnboardingDeparture.gathering.upperBound).line.x - middle) < 0.01)
        for time in Self.moments {
            let frame = departure.frame(at: time)
            #expect(frame.drop.z == 0 || frame.drop.x == middle)
            #expect(frame.bead.z == 0 || frame.bead.x == middle)
            #expect(frame.box.z == 0 || abs(frame.box.x - middle) < 0.01)
        }
    }

    @Test("Every moment can be drawn: no shape is inside out and no number is missing", arguments: departures)
    func soundness(departure: OnboardingDeparture) {
        for time in Self.moments {
            let frame = departure.frame(at: time)
            for value in [frame.stage, frame.line, frame.lineLight, frame.neck, frame.cut, frame.drop, frame.bead,
                          frame.box, frame.glass, frame.ripple, frame.content, frame.wave, frame.text, frame.forming] {
                #expect((0..<4).allSatisfy { value[$0].isFinite })
            }
            #expect(frame.drop.z >= 0 && frame.drop.w >= 0 && frame.box.z >= 0 && frame.box.w >= 0)
            #expect(frame.neck.w >= 0 && frame.cut.z >= 0 && frame.glass.x >= 0)
        }
    }

    @Test("One thing leads to the next, in about two seconds")
    func order() {
        let order = [
            OnboardingDeparture.ignition.lowerBound, OnboardingDeparture.gathering.lowerBound,
            OnboardingDeparture.stretching.lowerBound, OnboardingDeparture.snap, OnboardingDeparture.impact,
            OnboardingDeparture.clearing.lowerBound, OnboardingDeparture.rim.lowerBound,
            OnboardingDeparture.wave.lowerBound, OnboardingDeparture.welcoming.lowerBound, OnboardingDeparture.duration,
        ]
        #expect(zip(order, order.dropFirst()).allSatisfy { $0 < $1 })
        #expect((1.9...2.3).contains(OnboardingDeparture.duration))
        // The two lights are about to meet when the wave leaves.
        #expect(OnboardingDeparture.rim.contains(OnboardingDeparture.wave.lowerBound))
        #expect(OnboardingDeparture.welcoming.upperBound <= OnboardingDeparture.duration)
    }

    @Test("The frame is laid out as the shader reads it")
    func layout() {
        #expect(MemoryLayout<OnboardingDepartureFrame>.stride == 17 * 16)
    }
}
#endif
