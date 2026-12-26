import SwiftUI

/// How close something is to running out, which the light of its bar tells: the theme's accent, then orange, then red.
/// From where the plan of an agent is told so too, see `ContextRing`.
nonisolated enum NeonLevel: Hashable, Sendable {

    case steady
    case low
    case critical

    /// `left` is what there still is, from 0 to 1.
    init(left: Double) {
        self = switch left {
        case ...0.05: .critical
        case ...0.20: .low
        default:      .steady
        }
    }

    /// WCAG asks 3:1 of what is no text. A little more is left for the track under it and for the shades of the tube.
    private static let contrast = 4.0

    /// Bright enough to be told from its track on every theme's grounds. For words there is `SettingsInk.word`.
    func color(
        in colorScheme: ColorScheme,
        on theme      : CoCoTheme
    ) -> Color {
        let color: Color = switch self {
        case .steady:   Color(theme.accentColorName)
        case .low:      .orange
        case .critical: .red
        }
        return color.legible(in: colorScheme, on: theme, contrast: Self.contrast)
    }
}
