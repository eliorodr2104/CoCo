import SwiftUI

nonisolated extension Color.Resolved {

    /// This colour laid on an opaque `ground`, as the screen blends them.
    func over(
        _ ground: Color.Resolved,
        opacity : Double = 1
    ) -> Color.Resolved {
        let share = self.opacity * Float(opacity)
        return Color.Resolved(
            red  : red * share + ground.red * (1 - share),
            green: green * share + ground.green * (1 - share),
            blue : blue * share + ground.blue * (1 - share)
        )
    }

    /// WCAG contrast ratio of two opaque colours.
    func contrast(with other: Color.Resolved) -> Double {
        let (one, two) = (Double(luminance), Double(other.luminance))
        return (max(one, two) + 0.05) / (min(one, two) + 0.05)
    }

    private var luminance: Float {
        0.2126 * linearRed + 0.7152 * linearGreen + 0.0722 * linearBlue
    }
}
