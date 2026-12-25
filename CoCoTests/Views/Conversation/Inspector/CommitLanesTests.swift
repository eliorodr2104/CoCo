#if os(macOS)
import Testing
@testable import CoCo

@MainActor
struct CommitLanesTests {

    /// A merge on lane 0, with a branch on lane 1 that only the second commit is on.
    private func graph(head: String = "m") -> GitGraph {
        GitGraph([("m", ["b", "f"]), ("f", ["b"]), ("b", ["c"]), ("c", ["d"]), ("d", [])].map { hash, parents in
            GitHistory.Commit(hash: hash, parents: parents, subject: hash, isHead: hash == head)
        })
    }

    private func lanes(_ graph: GitGraph, _ index: Int, pointed: Int? = nil) -> CommitLanes {
        CommitLanes(
            graph    : graph,
            index    : index,
            lit      : pointed.map { (lane: graph.rows[$0].lane, rows: graph.branch(of: $0)) },
            isPointed: pointed == index
        )
    }

    @Test("Along one branch, only the row the pointer leaves and the one it goes to are drawn again")
    func pointer() {
        let graph = graph()
        let drawn = graph.rows.indices.filter { lanes(graph, $0, pointed: 2) != lanes(graph, $0, pointed: 3) }
        #expect(drawn == [2, 3])
    }

    @Test("A branch that is lit or put out is drawn again, and so are the lines it dims")
    func branches() {
        let graph = graph()
        #expect(graph.rows[1].lane == 1 && graph.rows[2].lane == 0)
        // From one branch to the other: every row whose lines one of them runs past.
        #expect(lanes(graph, 0, pointed: 1) != lanes(graph, 0, pointed: 2))
        for index in graph.rows.indices {
            #expect(lanes(graph, index) != lanes(graph, index, pointed: 1))
            #expect(lanes(graph, index) == lanes(graph, index))
        }
    }

    @Test("A commit that is another, or stands elsewhere, is drawn again, and one that stayed is not")
    func commits() {
        let old = graph(), new = graph(head: "b")
        #expect(old.rows.indices.filter { lanes(old, $0) != lanes(new, $0) } == [0, 2])
        #expect(lanes(old, 0) != lanes(old, 2))

        // A line that comes down from the row above is drawn in this one.
        let line = GitGraph(["m", "f", "b"].map { GitHistory.Commit(hash: $0, parents: [], subject: $0) })
        let fork = GitGraph([("m", ["f"]), ("f", []), ("b", [])].map { GitHistory.Commit(hash: $0, parents: $1, subject: $0) })
        #expect(lanes(line, 1) != lanes(fork, 1))
        // Its lines are not the last any more.
        let longer = GitGraph(["m", "f", "b", "a"].map { GitHistory.Commit(hash: $0, parents: [], subject: $0) })
        #expect(lanes(line, 2) != lanes(longer, 2))
    }
}
#endif
