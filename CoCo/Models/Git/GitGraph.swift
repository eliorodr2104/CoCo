import Foundation

/// Commits one under the other, each on a lane, and the lines that join them.
nonisolated struct GitGraph: Sendable, Hashable {

    /// A line from a row down to the next, or on past the last one.
    struct Edge: Sendable, Hashable {
        let from: Int
        let to  : Int
        /// The branch it belongs to, for its colour.
        let lane: Int
    }

    struct Row: Sendable, Hashable {
        let commit: GitHistory.Commit
        let lane  : Int
        fileprivate(set) var edges: [Edge] = []
    }

    private(set) var rows: [Row] = []
    /// How many lanes it is wide.
    private(set) var lanes = 1

    /// The rows the branch of the commit at `index` runs past, from the first line on its lane that leads to it to
    /// the last one that comes from it. A line belongs to the row it leaves.
    func branch(of index: Int) -> Range<Int> {
        let lane = rows[index].lane
        func goesOn(_ row: Int) -> Bool { rows[row].edges.contains { $0.lane == lane && $0.from == lane && $0.to == lane } }

        var start = index
        while start > 0, goesOn(start - 1) { start -= 1 }
        // Where another commit was made from it, as a merge.
        if start > 0, rows[start - 1].edges.contains(where: { $0.lane == lane && $0.to == lane }) { start -= 1 }
        var end = index
        while end < rows.count, goesOn(end) { end += 1 }
        // Where it left another.
        if end < rows.count, rows[end].edges.contains(where: { $0.lane == lane && $0.from == lane }) { end += 1 }
        return start ..< end
    }

    var hasUnpushed: Bool { rows.contains(where: \.commit.isUnpushed) }

    /// `commits` from the latest. A parent that is not among them is looked for further down, past the end.
    init(_ commits: [GitHistory.Commit]) {
        // The commit each lane goes down to.
        var waiting: [String?] = []
        var open   : [(from: Int, lane: Int)] = []
        for commit in commits {
            let lane = waiting.firstIndex(of: commit.hash) ?? waiting.firstIndex(of: nil) ?? waiting.count
            if !rows.isEmpty {
                rows[rows.count - 1].edges = open.map { Edge(from: $0.from, to: waiting[$0.lane] == commit.hash ? lane : $0.lane, lane: $0.lane) }
            }
            for place in waiting.indices where waiting[place] == commit.hash { waiting[place] = nil }
            if lane == waiting.count { waiting.append(nil) }
            open = waiting.indices.filter { waiting[$0] != nil }.map { (from: $0, lane: $0) }
            for (index, parent) in commit.parents.enumerated() {
                let next = index == 0 ? lane : waiting.firstIndex(of: parent) ?? waiting.firstIndex(of: nil) ?? waiting.count
                if next == waiting.count { waiting.append(nil) }
                waiting[next] = parent
                open.append((from: lane, lane: next))
            }
            rows.append(Row(commit: commit, lane: lane))
            lanes = max(lanes, waiting.count)
        }
        if !rows.isEmpty { rows[rows.count - 1].edges = open.map { Edge(from: $0.from, to: $0.lane, lane: $0.lane) } }
    }
}
