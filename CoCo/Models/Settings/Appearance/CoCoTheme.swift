import Foundation

/// Built-in CoCo color themes offered during onboarding and reusable in Settings.
///
/// All palette colors live in `Assets.xcassets/Themes` with adaptive Light and Dark variants;
/// this model exposes only semantic asset color names.
nonisolated enum CoCoTheme: String, CaseIterable, Sendable, Hashable, Codable, Identifiable {

    case graphite
    case tokyoNight
    case nord
    case monokai
    case gruvbox
    case solarized

    var id: String { rawValue }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if let match = Self(rawValue: raw) {
            self = match
            return
        }
        // Migrate legacy theme identifiers saved before the standard palette rename.
        switch raw {
        case "midnight": self = .tokyoNight
        case "forest":   self = .monokai
        case "amber":    self = .gruvbox
        case "paper":    self = .solarized
        default:         self = .graphite
        }
    }

    var title: String {
        switch self {
        case .graphite:   "Graphite"
        case .tokyoNight: "Tokyo Night"
        case .nord:       "Nord"
        case .monokai:    "Monokai"
        case .gruvbox:    "Gruvbox"
        case .solarized:  "Solarized"
        }
    }

    var subtitle: String {
        switch self {
        case .graphite:   "High-contrast neutral canvas with purple accent"
        case .tokyoNight: "Indigo night palette with crisp blue accent"
        case .nord:       "Muted arctic frost palette"
        case .monokai:    "Classic warm charcoal with magenta accent"
        case .gruvbox:    "Retro warm charcoal with amber orange accent"
        case .solarized:  "Balanced teal and warm cream palette"
        }
    }

    var prefersLightAppearance: Bool {
        self == .solarized
    }

    private var assetPrefix: String {
        switch self {
        case .graphite:   "ThemeGraphite"
        case .tokyoNight: "ThemeTokyoNight"
        case .nord:       "ThemeNord"
        case .monokai:    "ThemeMonokai"
        case .gruvbox:    "ThemeGruvbox"
        case .solarized:  "ThemeSolarized"
        }
    }

    var groundColorName : String { "\(assetPrefix)Ground" }
    var surfaceColorName: String { "\(assetPrefix)Surface" }
    var bubbleColorName : String { "\(assetPrefix)Bubble" }
    var accentColorName : String { "\(assetPrefix)Accent" }
}
