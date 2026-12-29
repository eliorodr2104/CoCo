import SwiftUI
import Testing
@testable import CoCo

struct GitGraphTests {

    private func commit(_ hash: String, _ parents: String..., isHead: Bool = false) -> GitHistory.Commit {
        .init(hash: hash, parents: parents, subject: hash, isHead: isHead)
    }

    @Test("A merge opens a lane that closes where the branch left")
    func merge() {
        let graph = GitGraph([commit("m", "b", "f"), commit("f", "a"), commit("b", "a"), commit("a")])
        #expect(graph.rows.map(\.lane) == [0, 1, 0, 0])
        #expect(graph.lanes == 2)
        #expect(graph.rows[0].edges == [.init(from: 0, to: 0, lane: 0), .init(from: 0, to: 1, lane: 1)])
        #expect(graph.rows[1].edges == [.init(from: 0, to: 0, lane: 0), .init(from: 1, to: 1, lane: 1)])
        // Both go down to the same commit.
        #expect(graph.rows[2].edges.map(\.to) == [0, 0])
        #expect(graph.rows[3].edges.isEmpty)
    }

    @Test("The lines go on where a parent is not shown, and a free lane is used again")
    func open() {
        let graph = GitGraph([commit("x", "a"), commit("y", "a"), commit("a", "z"), commit("w")])
        #expect(graph.rows.map(\.lane) == [0, 1, 0, 1])
        #expect(graph.rows[3].edges == [.init(from: 0, to: 0, lane: 0)])
    }

    @Test("Commits of the same second are put after what came of them")
    func order() {
        let history = GitHistory([commit("a"), commit("c", "b"), commit("b", "a")])
        #expect(history.commits.map(\.hash) == ["c", "b", "a"])
    }

    @Test("A worktree on an old commit is shown with its own past")
    func old() throws {
        let others  = (0 ..< 20).map { commit("n\($0)", "n\($0 + 1)") }
        let history = GitHistory(others + [commit("h", "g", isHead: true), commit("n20"), commit("g")])
        #expect(try #require(history.graph).rows.map(\.commit.hash) == ["h", "g"])
    }

    @Test("A log joins only the commits it lists in their order, and draws none it does not know")
    func log() throws {
        let history = GitHistory([commit("ccc", "bbb"), commit("bbb", "aaa"), commit("aaa")])
        #expect(try #require(history.graph(of: ["ccc", "aaa"])).rows.allSatisfy(\.edges.isEmpty))
        #expect(try #require(history.graph(of: ["ccc", "bbb"])).rows[0].edges.count == 1)
        let reversed = try #require(history.graph(of: ["aaa", "bbb"]))
        #expect(reversed.rows.map(\.lane) == [0, 0] && reversed.rows.allSatisfy(\.edges.isEmpty))
        #expect(history.graph(of: ["ddd"]) == nil)
    }

    @Test("A branch runs from the merge that took it in to the commit it left")
    func branch() {
        let graph = GitGraph([commit("m", "b", "g"), commit("g", "f"), commit("b", "a"), commit("f", "a"), commit("a", "z")])
        #expect(graph.rows.map(\.lane) == [0, 1, 0, 1, 0])
        #expect(graph.branch(of: 1) == 0 ..< 4 && graph.branch(of: 3) == 0 ..< 4)
        #expect(graph.branch(of: 0) == 0 ..< 5 && graph.branch(of: 4) == 0 ..< 5)
    }

    @Test("A line between two branches goes from the one's colour to the other's, and one within a branch keeps its own")
    func blends() {
        func resolved(_ colors: [Color]) -> [Color.Resolved] { colors.map { $0.resolve(in: EnvironmentValues()) } }
        func distance(_ a: Color.Resolved, _ b: Color.Resolved) -> Float { max(abs(a.red - b.red), abs(a.green - b.green), abs(a.blue - b.blue)) }

        let own   = (0 ... 1).flatMap { resolved(TranscriptColors.lanes(from: $0, to: $0, theme: .graphite)) }
        let blend = resolved(TranscriptColors.lanes(from: 0, to: 1, theme: .graphite))
        #expect(own.count == 2 && distance(own[0], own[1]) > 0.1)
        #expect(distance(blend[0], own[0]) < 0.01 && distance(blend[blend.count - 1], own[1]) < 0.01)
        #expect(zip(blend, blend.dropFirst()).allSatisfy { distance($0, $1) < distance(own[0], own[1]) / 2 })
    }
}
