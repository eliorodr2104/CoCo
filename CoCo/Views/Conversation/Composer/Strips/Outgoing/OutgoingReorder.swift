#if os(macOS)
import CoreGraphics
import Foundation

/// A queued row being dragged to another place in the list. Nothing is moved until it is let go: the rows
/// it passes only make room for it.
nonisolated struct OutgoingReorder: Equatable, Sendable {

    let id    : UUID
    /// Its row when it was taken.
    let origin: Int
    /// The rows it can go to: the steered ones before them always leave first.
    let range : ClosedRange<Int>
    var travel: CGFloat = 0

    /// The row it would fall into.
    var target: Int {
        min(max(origin + Int((travel / ComposerTab.height).rounded()), range.lowerBound), range.upperBound)
    }

    /// How far `row` is drawn from its place.
    func offset(of row: Int) -> CGFloat {
        if row == origin {
            return min(
                max(travel, CGFloat(range.lowerBound - origin) * ComposerTab.height),
                CGFloat(range.upperBound - origin) * ComposerTab.height
            )
        }
        if row > origin, row <= target {
            return -ComposerTab.height
        }
        if row < origin, row >= target {
            return ComposerTab.height
        }
        return 0
    }
}
#endif
