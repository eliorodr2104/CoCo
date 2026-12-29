#if os(macOS)
import Foundation

/// Beats of the welcome screen's one-time arrival, staged like a theater: the providers wait in
/// shadow, the luminous horizon comes down from above and lights them row by row, then rests behind
/// them. `OnboardingDescent` moves the line itself. Jumping to `settled` shows the finished screen.
nonisolated enum OnboardingArrival: Int, CaseIterable, Comparable, Sendable {

    case hidden
    case descending
    case settling
    case settled

    var startTime: Duration {
        switch self {
        case .hidden:     .zero
        case .descending: .milliseconds(200)
        case .settling:   .milliseconds(1200)
        case .settled:    .milliseconds(1550)
        }
    }

    static func < (
        lhs: OnboardingArrival,
        rhs: OnboardingArrival
    ) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
#endif
