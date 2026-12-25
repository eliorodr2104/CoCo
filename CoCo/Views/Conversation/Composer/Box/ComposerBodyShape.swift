#if os(macOS)
import SwiftUI

/// The composer's one outline: the box, the shoulder its strips stand in and the panel that rises out
/// of its top edge, joined by concave fillets so they read as a single piece of glass.
///
/// `rect` is the box with its shoulder. The panel rises above it, so nothing below ever moves.
nonisolated struct ComposerBodyShape: InsettableShape {

    static let cornerRadius : CGFloat = 20
    static let fillet       : CGFloat = 16
    static let shoulderInset: CGFloat = 14

    private static let shoulderFillet: CGFloat = 6
    /// Handle length that turns a cubic into a quarter of a circle.
    private static let quarter: CGFloat = 0.5523

    var bulge = ComposerBulge()
    /// The room the strips on the box have in `rect`, which they take and leave at once.
    var shoulder: CGFloat = 0
    /// How high the shoulder stands, on its way to that room or back.
    var rise    : CGFloat = 0
    var inset   : CGFloat = 0

    var animatableData: AnimatablePair<
        AnimatablePair<CGFloat, CGFloat>,
        AnimatablePair<CGFloat, AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>>
    > {
        get {
            AnimatablePair(
                AnimatablePair(bulge.left, bulge.right),
                AnimatablePair(bulge.height, AnimatablePair(bulge.round, AnimatablePair(inset, rise)))
            )
        }
        set {
            bulge.left   = newValue.first.first
            bulge.right  = newValue.first.second
            bulge.height = newValue.second.first
            bulge.round  = newValue.second.second.first
            inset        = newValue.second.second.second.first
            rise         = newValue.second.second.second.second
        }
    }

    /// How far in the shoulder stands. It grows with the first strip, so the box's own corners never jump.
    static func shoulderInset(at height: CGFloat) -> CGFloat {
        min(max(height, 0) / 2, shoulderInset)
    }

    func inset(by amount: CGFloat) -> Self {
        var shape = self
        shape.inset += amount
        return shape
    }

    func path(in rect: CGRect) -> Path {
        let box = CGRect(
            x     : rect.minX,
            y     : rect.minY + shoulder,
            width : rect.width,
            height: rect.height - shoulder
        )
        .insetBy(dx: inset, dy: inset)
        guard box.width > 0, box.height > 0 else { return Path() }

        // Glass draws a rounded rectangle for far less than an outline of our own.
        if rise <= 0.05, bulge.isFlat {
            let radius = min(max(Self.cornerRadius - inset, 0), min(box.width, box.height) / 2)
            return Path(roundedRect: box, cornerRadius: radius, style: .circular)
        }

        let leading  = side(in: box, of: rect, isTrailing: false)
        let trailing = side(in: box, of: rect, isTrailing: true)
        var path     = Path()
        path.move(to: leading[0].from)
        for curve in leading {
            path.addLine(to: curve.from)
            path.addCurve(to: curve.to, control1: curve.leaving, control2: curve.arriving)
        }
        for curve in trailing.reversed() {
            path.addLine(to: curve.to)
            path.addCurve(to: curve.from, control1: curve.arriving, control2: curve.leaving)
        }
        path.closeSubpath()
        return path
    }

    private struct Curve {

        var from    : CGPoint
        var leaving : CGPoint
        var arriving: CGPoint
        var to      : CGPoint
    }

    /// One level of the outline: the box, the shoulder on it or the panel on them.
    private struct Level {

        /// Distance of its wall from the box's side.
        var wall  : CGFloat
        var top   : CGFloat
        var corner: CGFloat
        var fillet: CGFloat = 0
    }

    private func levels(
        in box    : CGRect,
        of rect   : CGRect,
        isTrailing: Bool
    ) -> [Level] {
        let radius = min(max(Self.cornerRadius - inset, 0), min(box.width, box.height) / 2)
        var levels = [Level(wall: 0, top: box.minY, corner: radius)]
        if rise > 0.05 {
            levels.append(
                Level(
                    wall  : Self.shoulderInset(at: rise),
                    top   : box.minY - rise,
                    corner: radius,
                    fillet: max(Self.shoulderFillet + inset, 0)
                )
            )
        }
        if !bulge.isFlat {
            let base  = levels[levels.count - 1]
            let left  = max(bulge.left, base.wall)
            let right = max(rect.width - bulge.right, base.wall)
            let span  = box.width - left - right
            guard span > 1 else { return levels }

            levels.append(
                Level(
                    wall  : isTrailing ? right : left,
                    top   : base.top - bulge.height,
                    corner: min(max(bulge.round - inset, 0), span / 2),
                    fillet: max(Self.fillet + inset, 0)
                )
            )
        }
        return levels
    }

    /// One side of the outline, from the bottom up. The trailing side is the leading one mirrored.
    private func side(
        in box    : CGRect,
        of rect   : CGRect,
        isTrailing: Bool
    ) -> [Curve] {
        let levels = levels(in: box, of: rect, isTrailing: isTrailing)
        let radius = levels[0].corner
        let q      = 1 - Self.quarter

        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: isTrailing ? box.maxX - x : box.minX + x, y: y)
        }

        var curves = [
            Curve(
                from    : point(radius, box.maxY),
                leaving : point(radius * q, box.maxY),
                arriving: point(0, box.maxY - radius * q),
                to      : point(0, box.maxY - radius)
            ),
        ]
        // Where the wall of the current level meets its corner, and how the corner is squeezed when
        // the level is still too low for it.
        var shoulderY = box.minY + radius
        var squeeze   : CGFloat = 1

        for (index, level) in levels.enumerated() {
            let corner = level.corner
            guard index + 1 < levels.count else {
                let height = shoulderY - level.top
                let lean   = (1 - squeeze) * Self.quarter * corner
                curves.append(
                    Curve(
                        from    : point(level.wall, shoulderY),
                        leaving : point(level.wall + lean, shoulderY - height * Self.quarter),
                        arriving: point(level.wall + corner * q, level.top),
                        to      : point(level.wall + corner, level.top)
                    )
                )
                break
            }

            // The next level's fillet rests on this top edge or, when there is no room for it there,
            // on this corner: a circle of its radius touching both the corner and the wall.
            let next   = levels[index + 1]
            let height = level.top - next.top
            let reach  = corner + next.fillet
            let across = max(reach - (next.wall - level.wall), 0)
            let down   = (reach * reach - across * across).squareRoot()
            let turn   = reach > 0 ? acos(min(across / reach, 1)) : 0
            let handle = 4 / 3 * tan(turn / 4)
            let tangent = reach > 0
                ? CGVector(dx: down / reach, dy: -across / reach)
                : CGVector(dx: 0, dy: -1)

            var landing = point(next.wall - next.fillet, level.top)
            var foot    = CGPoint(x: next.wall - next.fillet, y: level.top)
            if across > 0, reach > 0 {
                foot    = CGPoint(
                    x: level.wall + corner - across / reach * corner,
                    y: level.top + corner - down / reach * corner
                )
                landing = point(foot.x, foot.y)
            }
            // This corner, as far as the fillet leaves it.
            let end = across > 0 ? foot : CGPoint(x: level.wall + corner, y: level.top)
            curves.append(
                Curve(
                    from    : point(level.wall, shoulderY),
                    leaving : point(level.wall, shoulderY - handle * corner),
                    arriving: point(
                        end.x - tangent.dx * handle * corner,
                        end.y - tangent.dy * handle * corner
                    ),
                    to      : across > 0 ? landing : point(end.x, end.y)
                )
            )

            // The wall starts where the fillet ends: above the edge on the flat, below it on the corner.
            let rise = down - corner
            let nextCorner = next.corner
            if rise > 0 {
                squeeze   = min(1, height / max(rise + nextCorner, 1))
                shoulderY = level.top - rise * squeeze
            } else {
                squeeze   = 1
                shoulderY = level.top - rise
            }
            let lean = (1 - squeeze) * handle * next.fillet
            curves.append(
                Curve(
                    from    : landing,
                    leaving : point(
                        foot.x + tangent.dx * handle * next.fillet,
                        foot.y + tangent.dy * handle * next.fillet
                    ),
                    arriving: point(next.wall - lean, shoulderY + handle * next.fillet * squeeze),
                    to      : point(next.wall, shoulderY)
                )
            )
            // The corner takes what is left of the height.
            shoulderY = min(shoulderY, next.top + nextCorner * squeeze)
        }
        return curves
    }
}
#endif
