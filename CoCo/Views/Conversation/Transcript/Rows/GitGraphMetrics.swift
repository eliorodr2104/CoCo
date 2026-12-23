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

    /// Where the words start.
    static func indent(_ graph: GitGraph) -> CGFloat {
        x(of: graph.lanes - 1) + dot + 12
    }
}
