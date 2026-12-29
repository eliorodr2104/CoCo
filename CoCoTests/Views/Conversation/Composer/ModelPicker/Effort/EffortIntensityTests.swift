#if os(macOS)
import SwiftUI
import Testing
@testable import CoCo

@Suite("Effort intensity")
struct EffortIntensityTests {

    private nonisolated static let schemes: [ColorScheme] = [.light, .dark]

    private func ramp(_ names: String...) -> [EffortIntensity] {
        let offered = names.compactMap(ReasoningEffort.init(rawValue:))
        return offered.map { EffortIntensity(of: $0, among: offered) }
    }

    private func red(_ intensity: EffortIntensity?) -> Double? {
        if case .intense(let red) = intensity { red } else { nil }
    }

    @Test("What CoCo knows is quiet, then the accent, then more and more red")
    func presets() throws {
        let all = ramp("low", "medium", "high", "xhigh", "max", "ultra")
        #expect(Array(all.prefix(3)) == [.calm, .balanced, .balanced])
        let reds = try all.suffix(3).map { try #require(red($0)) }
        #expect(reds == reds.sorted() && Set(reds).count == 3)
        #expect(try #require(reds.last) > 0.5)

        #expect(ramp("minimal", "low", "medium", "high") == [.calm, .calm, .balanced, .balanced])
        #expect(ramp("low", "high") == [.calm, .balanced])
        #expect(red(ramp("medium", "ultrathink").last) == reds.last)
        // However it is written.
        #expect(ramp("X-High").map { red($0) != nil } == [true] && ramp("extra_high") == ramp("xhigh"))
    }

    @Test("A level only the agent knows goes by its place, and the last of them is the most")
    func ownLevels() throws {
        let own = ramp("glance", "ponder", "obsess")
        #expect(Array(own.prefix(2)) == [.calm, .balanced])
        #expect(red(own.last) == red(ramp("ultra").first))

        // One after the most CoCo knows is more still.
        let codex = ramp("low", "medium", "high", "xhigh", "ultra", "persistent")
        let reds  = codex.suffix(3).compactMap(red)
        #expect(reds.count == 3 && reds == reds.sorted() && Set(reds).count == 3)
        #expect(ramp("only") == [.balanced])
        #expect(EffortIntensity(of: .max, among: []) == ramp("max").first)
        #expect(EffortIntensity(of: try #require(ReasoningEffort(rawValue: "?")), among: [.low]) == .balanced)
    }

    @Test("The more it drives, the brighter and longer the light")
    func escalates() {
        let steps: [EffortIntensity] = [.calm, .balanced, .intense(red: 1)]
        #expect(steps.map(\.strength) == steps.map(\.strength).sorted() && Set(steps.map(\.strength)).count == 3)
        #expect(steps.map(\.duration) == steps.map(\.duration).sorted() && steps.allSatisfy { $0.duration < 1 })
    }

    @Test("Every level is read at 4.5:1 on the glass over its theme, with its capsule under it and without", arguments: CoCoTheme.allCases, schemes)
    func contrast(theme: CoCoTheme, scheme: ColorScheme) {
        let offered = ReasoningEffort.presets
        for effort in offered {
            let intensity = EffortIntensity(of: effort, among: offered)
            let ink       = rgb(intensity.ink(in: scheme, on: theme), in: scheme)
            let fill      = rgb(intensity.color(on: theme), in: scheme)
            for ground in [theme.surfaceColorName, theme.groundColorName] {
                let glass   = EffortIntensity.glass(in: scheme)
                let base    = rgb(Color(ground), in: scheme).map { $0 * (1 - glass) + (scheme == .dark ? glass : 0) }
                let capsule = zip(fill, base).map { $0 * EffortIntensity.tint + $1 * (1 - EffortIntensity.tint) }
                for under in [base, capsule] {
                    let ratio = contrast(ink, under)
                    #expect(ratio >= 4.5, "\(theme.title) \(scheme) \(effort.title) on \(ground): \(ratio)")
                }
            }
        }
    }

    @Test("The highest level has red in the accent, and is told from the one in the middle", arguments: CoCoTheme.allCases, schemes)
    func highest(theme: CoCoTheme, scheme: ColorScheme) {
        let offered = ReasoningEffort.presets
        let accent  = rgb(Color(theme.accentColorName), in: scheme)
        let top     = rgb(EffortIntensity(of: .ultra, among: offered).color(on: theme), in: scheme)
        let red     = rgb(.red, in: scheme)
        #expect(distance(top, red) < distance(accent, red) || distance(accent, red) < 0.1)

        // Monokai's accent is close to red as it is.
        #expect(distance(top, accent) > 0.12, "\(theme.title) \(scheme): \(distance(top, accent))")
        let inks = [ReasoningEffort.high, .ultra].map { rgb(EffortIntensity(of: $0, among: offered).ink(in: scheme, on: theme), in: scheme) }
        #expect(distance(inks[0], inks[1]) > 0.06, "\(theme.title) \(scheme): \(distance(inks[0], inks[1]))")
    }

    // Measured here on its own, and not with what the app measures with.

    private func rgb(_ color: Color, in scheme: ColorScheme) -> [Double] {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let resolved = color.resolve(in: environment)
        return [resolved.red, resolved.green, resolved.blue].map(Double.init)
    }

    private func contrast(_ one: [Double], _ two: [Double]) -> Double {
        let lights = [one, two].map { color in
            let linear = color.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2] + 0.05
        }
        return max(lights[0], lights[1]) / min(lights[0], lights[1])
    }

    private func distance(_ one: [Double], _ two: [Double]) -> Double {
        zip(one, two).map { ($0 - $1) * ($0 - $1) }.reduce(0, +).squareRoot()
    }
}
#endif
