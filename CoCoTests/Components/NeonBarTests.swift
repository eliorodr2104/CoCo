#if os(macOS)
import SwiftUI
import Testing
@testable import CoCo

@Suite("Neon bars")
struct NeonBarTests {

    private nonisolated static let schemes: [ColorScheme] = [.light, .dark]

    private func segment(
        _ id       : String,
        _ condition: NeonSegment.Condition = .open,
        left       : Double? = 0.5
    ) -> NeonSegment {
        NeonSegment(id: id, name: id, condition: condition, left: left, words: "")
    }

    // MARK: - Math

    @Test("The light is as long as what is left, never past its track, and a little still shows")
    func width() {
        let size = CGSize(width: 200, height: 8)
        #expect(NeonBar.width(of: 0, in: size) == 0)
        #expect(NeonBar.width(of: -1, in: size) == 0)
        #expect(NeonBar.width(of: 0.001, in: size) == 4)
        #expect(NeonBar.width(of: 0.25, in: size) == 50)
        #expect(NeonBar.width(of: 1, in: size) == 200)
        #expect(NeonBar.width(of: 3, in: size) == 200)
        #expect(NeonBar.width(of: 0.5, in: .zero) == 0)
        // Narrower than it is tall, as with very many accounts.
        #expect(NeonBar.width(of: 0.5, in: CGSize(width: 2, height: 8)) == 2)
    }

    @Test("A figure out of range is brought into it, and one that is no number is none")
    func fractions() {
        #expect(segment("a", left: 1.4).left == 1)
        #expect(segment("a", left: -0.2).left == 0)
        #expect(segment("a", left: .nan).left == nil)
        #expect(segment("a", left: .infinity).left == nil)
        #expect(segment("a", left: nil).fill == 0)
    }

    @Test("Only what can be used now is lit, and what stops it is told by more than its colour")
    func conditions() {
        #expect(segment("a", .open, left: 0.7).fill == 0.7)
        #expect(!segment("a", .open).isHatched)
        for condition in [NeonSegment.Condition.spent, .paused, .refused, .unknown] {
            #expect(segment("a", condition, left: 0.7).fill == 0)
            #expect(segment("a", condition).isHatched == (condition != .spent))
        }
        #expect(segment("a", .spent).level == .critical)
        #expect(segment("a", .refused).level == .critical)
        #expect(segment("a", .paused).level == .low)
        #expect(segment("a", .unknown).level == nil)
    }

    @Test("It warns near the end", arguments: [
        (1.0, NeonLevel.steady), (0.21, .steady), (0.2, .low), (0.06, .low), (0.05, .critical), (0, .critical),
    ])
    func levels(left: Double, level: NeonLevel) {
        #expect(NeonLevel(left: left) == level)
    }

    // MARK: - Parts

    @Test("Only the ends of the whole line are round")
    func ends() {
        let parts = ["a", "b", "c"].map { segment($0) }
        #expect(NeonSegmentedBar.roundEnds(of: "a", in: parts) == .leading)
        #expect(NeonSegmentedBar.roundEnds(of: "b", in: parts) == [])
        #expect(NeonSegmentedBar.roundEnds(of: "c", in: parts) == .trailing)
        #expect(NeonSegmentedBar.roundEnds(of: "a", in: [segment("a")]) == .horizontal)
        #expect(NeonSegmentedBar.roundEnds(of: "a", in: []) == [])
    }

    @Test("The arrow keys go from part to part, and stay at the ends")
    func neighbours() {
        let parts = ["a", "b", "c"].map { segment($0) }
        #expect(NeonSegmentedBar.neighbour(of: nil, in: parts, by: 1) == "a")
        #expect(NeonSegmentedBar.neighbour(of: "gone", in: parts, by: 1) == "a")
        #expect(NeonSegmentedBar.neighbour(of: "a", in: parts, by: 1) == "b")
        #expect(NeonSegmentedBar.neighbour(of: "a", in: parts, by: -1) == "a")
        #expect(NeonSegmentedBar.neighbour(of: "c", in: parts, by: 1) == "c")
        #expect(NeonSegmentedBar.neighbour(of: nil, in: [], by: 1) == nil)
    }

    // MARK: - Contrast

    /// WCAG asks 3:1 of what is no text.
    @Test("The light is told from the ground and from its track in every theme", arguments: CoCoTheme.allCases, schemes)
    func contrast(theme: CoCoTheme, scheme: ColorScheme) {
        for level in [NeonLevel.steady, .low, .critical] {
            let color = level.color(in: scheme, on: theme)
            for name in [theme.groundColorName, theme.surfaceColorName] {
                let ground = rgb(Color(name), in: scheme)
                let track  = over(ground, .primary.opacity(NeonBar.track), in: scheme)
                let spent  = over(ground, color.opacity(NeonBar.spentTrack), in: scheme)
                for shade in NeonBar.tube(of: color, in: scheme) {
                    let light = rgb(shade, in: scheme)
                    #expect(ratio(light, ground) >= 3, "\(theme.title) \(scheme) \(level) on \(name): \(ratio(light, ground))")
                    #expect(ratio(light, track) >= 3, "\(theme.title) \(scheme) \(level) on its track: \(ratio(light, track))")
                }
                // The rim is what tells a part with nothing left.
                let rim = over(ground, color.opacity(0.7), in: scheme)
                #expect(ratio(rim, ground) >= 2, "\(theme.title) \(scheme) \(level) rim: \(ratio(rim, ground))")
                #expect(spent != track)
            }
        }
    }

    private func rgb(_ color: Color, in scheme: ColorScheme) -> [Double] {
        let resolved = color.resolve(in: environment(scheme))
        return [resolved.red, resolved.green, resolved.blue].map(Double.init)
    }

    private func over(_ ground: [Double], _ color: Color, in scheme: ColorScheme) -> [Double] {
        let resolved = color.resolve(in: environment(scheme))
        let opacity  = Double(resolved.opacity)
        return zip([resolved.red, resolved.green, resolved.blue].map(Double.init), ground).map { $0 * opacity + $1 * (1 - opacity) }
    }

    private func environment(_ scheme: ColorScheme) -> EnvironmentValues {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        return environment
    }

    private func ratio(_ one: [Double], _ two: [Double]) -> Double {
        let lights = [one, two].map { color in
            let linear = color.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2] + 0.05
        }
        return max(lights[0], lights[1]) / min(lights[0], lights[1])
    }
}
#endif
