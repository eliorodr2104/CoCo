import CoreGraphics

/// Where the lanes of a history are, beside its words.
nonisolated enum GitGraphMetrics {

    static let dot  : CGFloat = 4
    static let pitch: CGFloat = 14
    /// How far the lines go on under the last commit.
    static let tail : CGFloat = 13

    /// ponytail: past this many, lanes are drawn over the last; scroll sideways if that is ever common.
    static let lanes = 6

    static func x(of lane: Int) -> CGFloat {
        dot + 3 + CGFloat(min(lane, lanes - 1)) * pitch
    }

    /// From a commit down to the next, bending only between the two.
    static func line(from start: CGPoint, to end: CGPoint) -> CGPath {
        let half = (start.y + end.y) / 2
        let path = CGMutablePath()
        path.move(to: start)
        path.addCurve(to: end, control1: CGPoint(x: start.x, y: half), control2: CGPoint(x: end.x, y: half))
        return path
    }

    /// Where the words start.
    static func indent(_ graph: GitGraph) -> CGFloat {
        x(of: graph.lanes - 1) + dot + 12
    }
}
