import SwiftUI

/// How hard a level of effort drives its model, which its colour tells: quiet, then the theme's accent, then the accent
/// with more and more red in it.
///
/// The levels CoCo knows mean the same whatever they are offered with. One an agent named itself goes by its place among
/// the others, the last of which is the most there is.
nonisolated enum EffortIntensity: Hashable, Sendable {

    case calm
    case balanced
    /// `red` is how much of it is in the accent, from 0 to 1.
    case intense(red: Double)

    /// How much of the colour itself is laid under the level that is chosen.
    static let tint = 0.16

    /// How much white the panel's glass has over the theme's grounds in the dark, and how much black in the light, as
    /// measured on the screen, and a little more.
    static func glass(in colorScheme: ColorScheme) -> Double {
        colorScheme == .dark ? 0.13 : 0.08
    }

    /// The red in the first of the intense levels, and in the last.
    private static let red = 0.55...0.85

    /// How bright the light is that goes over the word, and how long it takes.
    var strength: Double {
        switch self {
            case .calm    : 0.35
            case .balanced: 0.7
            case .intense : 1
        }
    }

    var duration: TimeInterval {
        switch self {
            case .calm    : 0.45
            case .balanced: 0.6
            case .intense : 0.75
        }
    }

    /// By their letters alone: `x-high`, `X High` and `xhigh` are one.
    private static let known: [String: EffortIntensity] = {
        let names: [(EffortIntensity, [String])] = [
            (.calm, ["none", "off", "minimal", "min", "lowest", "low", "light", "fast"]),
            (.balanced, ["medium", "normal", "standard", "default", "high"]),
            (.intense(red: red.upperBound), ["xhigh", "extrahigh", "veryhigh", "max", "maximum", "highest", "ultra", "ultrathink"]),
        ]
        return Dictionary(uniqueKeysWithValues: names.flatMap { intensity, names in names.map { ($0, intensity) } })
    }()

    /// `offered` are the levels of the model, from the least to the most.
    init(
        of effort    : ReasoningEffort,
        among offered: [ReasoningEffort]
    ) {
        let intense = offered.indices.filter { Self.isIntense($0, among: offered) }
        guard let index = offered.firstIndex(of: effort) else {
            self = Self.named(effort) ?? .balanced
            return
        }

        if let rank = intense.firstIndex(of: index) {
            let part = intense.count > 1 ? Double(rank) / Double(intense.count - 1) : 1
            self = .intense(red: Self.red.lowerBound + (Self.red.upperBound - Self.red.lowerBound) * part)
        } else {
            self = Self.named(effort) ?? (index == 0 && offered.count > 1 ? .calm : .balanced)
        }
    }

    private static func named(_ effort: ReasoningEffort) -> EffortIntensity? {
        known[effort.rawValue.lowercased().filter(\.isLetter)]
    }

    /// An unknown level is when it is the last of several, or comes after one that is.
    private static func isIntense(
        _ index      : Int,
        among offered: [ReasoningEffort]
    ) -> Bool {
        func isNamedIntense(_ effort: ReasoningEffort) -> Bool {
            if case .intense = named(effort) { true } else { false }
        }
        guard named(offered[index]) == nil else { return isNamedIntense(offered[index]) }

        return index > 0 && (index == offered.count - 1 || offered[..<index].contains(where: isNamedIntense))
    }

    func color(on theme: CoCoTheme) -> Color {
        let accent = Color(theme.accentColorName)
        return switch self {
            case .calm:             accent.mix(with: .gray, by: 0.7)
            case .balanced:         accent
            case .intense(let red): accent.mix(with: .red, by: red)
        }
    }

    /// The colour of its words, readable on the glass of the panel and on the tint of it that lies under them.
    func ink(
        in colorScheme: ColorScheme,
        on theme      : CoCoTheme
    ) -> Color {
        color(on: theme).legible(in: colorScheme, on: theme, tint: Self.tint, glass: Self.glass(in: colorScheme))
    }
}
