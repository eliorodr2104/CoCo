#if os(macOS)
import SwiftUI

/// The colours of a plan's rail in one theme and appearance. All are opaque: where a node lies over the line nothing
/// shows through, and nothing is drawn twice.
nonisolated struct PlanInk {

    /// The line that is still to go, and the ring of a step not started.
    let rest  : Color
    let ring  : Color
    let accent: Color
    let done  : Color
    /// The check in a node that is filled.
    let ground: Color
    let isDark: Bool

    init(theme: CoCoTheme, isDark: Bool) {
        let scheme: ColorScheme = isDark ? .dark : .light
        let ground = Color(theme.groundColorName)
        let ink: Color = isDark ? .white : .black
        rest        = ground.mix(with: ink, by: 0.2)
        ring        = ground.mix(with: ink, by: isDark ? 0.55 : 0.5)
        accent      = Color(theme.accentColorName).legible(in: scheme, on: theme)
        done        = TranscriptColors.done(theme).legible(in: scheme, on: theme)
        self.ground = ground
        self.isDark = isDark
    }

    func color(of state: PlanStep.State) -> Color {
        switch state {
        case .pending:    ring
        case .inProgress: accent
        case .completed:  done
        }
    }

    func resolved(_ color: Color, alpha: Double = 1) -> CGColor {
        var environment = EnvironmentValues()
        environment.colorScheme = isDark ? .dark : .light
        return color.opacity(alpha).resolve(in: environment).cgColor
    }
}
#endif
