#if DEBUG && os(macOS)
import SwiftUI

/// The one line the tree is made of: down the trunk, and out of it in a single bend. It is one path, never two that
/// meet, so there is no joint to see. The trunk's `x` and a row's `nodeY` put its edges on whole pixels.
nonisolated struct PrototypeBranch: Shape {

    static let lineWidth: CGFloat = 1.5
    static let pen      = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

    static let trunkX: CGFloat = 8.25
    static let nodeX : CGFloat = 24.25
    static let nodeY : CGFloat = 16.25
    /// How far over its node a branch leaves the trunk.
    static let rise  : CGFloat = 14
    /// Where words start, in rows and in headers.
    static let column: CGFloat = 35

    /// Where the line starts down the trunk.
    var top : CGFloat
    /// The height of the node it goes to.
    var y   : CGFloat
    /// Where it stops across, at the edge of what is there.
    var endX: CGFloat
    /// How much of the bend is there: 0 none of it, 1 all the way to the node.
    var length: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(top, y), AnimatablePair(endX, length)) }
        set {
            (top, y)       = (newValue.first.first, newValue.first.second)
            (endX, length) = (newValue.second.first, newValue.second.second)
        }
    }

    func path(in rect: CGRect) -> Path {
        guard length > 0.01 else { return Path() }

        let bend = Bend(y: y, endX: endX).cut(at: min(length, 1))
        var path = Path()
        path.move(to: CGPoint(x: Self.trunkX, y: min(top, bend.fork.y)))
        path.addLine(to: bend.fork)
        path.addCurve(to: bend.end, control1: bend.control1, control2: bend.control2)
        return path.offsetBy(dx: rect.minX, dy: rect.minY)
    }

    /// Out of the trunk along it, and into the node level.
    struct Bend: Equatable, Sendable {

        var fork    : CGPoint
        var control1: CGPoint
        var control2: CGPoint
        var end     : CGPoint

        init(y: CGFloat, endX: CGFloat) {
            fork     = CGPoint(x: trunkX, y: y - rise)
            control1 = CGPoint(x: trunkX, y: y - rise * 0.36)
            control2 = CGPoint(x: trunkX + (endX - trunkX) * 0.3, y: y)
            end      = CGPoint(x: endX, y: y)
        }

        /// The first part of the same curve.
        func cut(at share: CGFloat) -> Bend {
            func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
                CGPoint(x: a.x + (b.x - a.x) * share, y: a.y + (b.y - a.y) * share)
            }
            let (a, b, c) = (mid(fork, control1), mid(control1, control2), mid(control2, end))
            let (d, e)    = (mid(a, b), mid(b, c))
            var part      = self
            (part.control1, part.control2, part.end) = (a, d, mid(d, e))
            return part
        }
    }
}
#endif
