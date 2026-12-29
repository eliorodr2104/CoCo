import SwiftUI

/// The measures every line of a tree is drawn with, at rest and lit, so that the one lies exactly on the other.
nonisolated enum TreePath {

    static let lineWidth: CGFloat = 1
    /// Half a point in, where a line of one point covers whole pixels.
    static let trunk    : CGFloat = SidebarMetrics.rail / 2 + 0.5
    /// Where a branch ends, just before the row's words.
    static let tip      : CGFloat = SidebarMetrics.rail + SidebarMetrics.railGap - 5
    static let bend     : CGFloat = 8
    /// The rings, from their middle.
    static let head     : CGFloat = 3.5
    static let knot     : CGFloat = 2.5
}

nonisolated extension Path {

    mutating func addTrunk(from top: CGFloat, to bottom: CGFloat) {
        move(to: CGPoint(x: TreePath.trunk, y: top))
        addLine(to: CGPoint(x: TreePath.trunk, y: bottom))
    }

    /// Down the trunk and off it in an arc that touches both, without lifting the pen.
    mutating func addBranch(from top: CGFloat, to row: CGFloat) {
        move(to: CGPoint(x: TreePath.trunk, y: top))
        addArc(
            tangent1End: CGPoint(x: TreePath.trunk, y: row),
            tangent2End: CGPoint(x: TreePath.tip, y: row),
            radius     : TreePath.bend
        )
        addLine(to: CGPoint(x: TreePath.tip, y: row))
    }
}
