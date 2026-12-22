#if os(macOS)
import SwiftUI

/// The horizon's way down from above the window to its place between the two rows, as a function of
/// the time. The line, its glow and the tiles all read their position from here instead of running
/// an animation each, so a tile always brightens when the line reaches it, even if a frame is late.
nonisolated struct OnboardingDescent: Equatable, Sendable {

    /// When the line started down, or `nil` while it is still waiting above the window.
    var start : Date?
    /// Distance from the window's top edge to the line at rest.
    var height: CGFloat

    static let duration: TimeInterval = 1.3

    /// Brings everything to rest when the arrival is skipped halfway.
    static let skip = Animation.easeOut(duration: 0.18)

    /// How far above the window the line waits, out of sight.
    static let margin: CGFloat = 50

    /// Leaves gently and spends most of its time slowing down.
    private static let curve = UnitCurve.bezier(
        startControlPoint: UnitPoint(x: 0.4, y: 0.05),
        endControlPoint  : UnitPoint(x: 0.35, y: 1)
    )

    /// Where the line is at `date`, relative to its place at rest: negative above it, then `0`.
    func offset(at date: Date) -> CGFloat {
        let travel = height + Self.margin
        guard let start else { return -travel }

        let progress = min(max(date.timeIntervalSince(start) / Self.duration, 0), 1)
        return travel * (Self.curve.value(at: progress) - 1)
    }

    /// How lit something is, from `0` to `1`, as the line moves through `range`.
    static func exposure(
        over range: ClosedRange<CGFloat>,
        offset    : CGFloat
    ) -> Double {
        let length = max(range.upperBound - range.lowerBound, 1)
        let linear = min(max((offset - range.lowerBound) / length, 0), 1)
        return Double(linear * linear * (3 - 2 * linear))
    }
}
#endif
