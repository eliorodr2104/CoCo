import SwiftUI

nonisolated extension Spring {

    /// How long until what goes `distance` with it is in its place, to half a point, and stays there.
    ///
    /// An animation does not tell: it is `logicallyComplete` some points off, and `removed` only long after it is seen
    /// to end.
    func rest(over distance: CGFloat) -> Duration {
        .seconds(settlingDuration(fromValue: 0, toValue: max(distance, 1), initialVelocity: 0, epsilon: 0.5))
    }
}
