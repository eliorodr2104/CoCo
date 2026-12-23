#if os(macOS)
import SwiftUI

/// Where a file is being held, over the composer or just outside it. The outline itself decides which:
/// beside the shoulder or a panel is outside, however much of the view's rectangle is there.
nonisolated struct ComposerDrag: Equatable, Sendable {

    /// How far from the glass a file starts to light it.
    static let reach: CGFloat = 36

    var x: CGFloat
    /// Height over the body's bottom edge, which stays put when an attachment makes the body taller.
    var rise: CGFloat
    /// Letting go here attaches the file.
    let isOver: Bool
    /// From `0`, a whole `reach` away, to `1` on the glass.
    let closeness: Double

    /// `nil` when `point`, in the body's own space, is too far to matter.
    init?(
        at point  : CGPoint,
        over shape: ComposerBodyShape,
        in size   : CGSize
    ) {
        let outline = shape.path(in: CGRect(origin: .zero, size: size))
        let bounds  = outline.boundingRect
        isOver = outline.contains(point)
        let away = hypot(
            max(bounds.minX - point.x, 0, point.x - bounds.maxX),
            max(bounds.minY - point.y, 0, point.y - bounds.maxY)
        )
        guard away < Self.reach else { return nil }

        x         = point.x
        rise      = size.height - point.y
        closeness = isOver ? 1 : 0.7 * (1 - away / Self.reach)
    }
}
#endif
