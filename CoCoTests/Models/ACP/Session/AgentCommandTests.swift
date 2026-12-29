import Foundation
import Testing
@testable import CoCo

struct AgentCommandTests {

    private func commands(_ json: String) throws -> [AgentCommand] {
        AgentCommand.list(in: try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8)))
    }

    @Test("Claude's commands and an ACP agent's are read alike, each name once and none that could not be typed")
    func readsBothShapes() throws {
        let list = try commands(#"""
            [{"name":"compact","description":"Shorten","argumentHint":"","aliases":["c"]},
             {"name":"review","description":"","argumentHint":"<pr>"},
             {"name":"/web","description":"Search","input":{"hint":"query"}},
             {"name":"compact","description":"Again"}, {"name":""}, {"name":"two words"}, {"description":"nameless"}]
            """#)
        #expect(list.map(\.name) == ["compact", "review", "web"])
        #expect(list.map(\.detail) == ["Shorten", nil, "Search"])
        #expect(list.map(\.hint) == [nil, "<pr>", "query"])
        #expect(AgentCommand.list(in: nil).isEmpty)
    }

    @Test("Neither many commands nor long descriptions get past their limits")
    func isBounded() {
        let many: JSONValue = .array((0..<2_000).map {
            .object(["name": .string("c\($0)"), "description": .string(String(repeating: "x", count: 5_000))])
        })
        let list = AgentCommand.list(in: many)
        #expect(list.count == AgentCommand.limit)
        #expect(list.allSatisfy { ($0.detail?.count ?? 0) <= 200 })
    }

    @Test("Only a word after a slash that begins the draft, alone, looks for a command", arguments: [
        ("/", ""), ("/Rev", "rev"), ("/plugin:skill", "plugin:skill"),
        ("", nil), ("rev", nil), (" /rev", nil), ("/rev 12", nil), ("/rev\n", nil), ("/" + String(repeating: "a", count: 101), nil),
    ] as [(String, String?)])
    func findsTheQuery(draft: String, query: String?) {
        #expect(AgentCommand.query(in: draft) == query)
    }

    @Test("Names that begin with the word come before those that only have it in them")
    func ranks() {
        let list = ["pr-review", "Review", "compact", "plugin:review", "reviewers"].compactMap { AgentCommand(name: $0) }
        #expect(AgentCommand.matching("review", in: list).map(\.name) == ["Review", "reviewers", "pr-review", "plugin:review"])
        #expect(AgentCommand.matching("", in: list) == list)
        #expect(AgentCommand.matching("zzz", in: list).isEmpty)
    }

    @Test("A command is told apart by its name, and by its description where the name says nothing", arguments: [
        ("compact", nil, .session), ("Usage", nil, .session), ("model", nil, .settings), ("review", nil, .skill),
        ("plugin:audit", "Look closely", .skill), ("deploy", "Ship it (project)", .skill), ("tidy", "A skill to tidy up", .skill),
        ("mcp__docs__find", nil, .tool), ("docs:find", "Find a page (MCP)", .tool), ("mcp", nil, .settings), ("hello", "Say it", .general),
    ] as [(String, String?, AgentCommandKind)])
    func tellsKinds(name: String, detail: String?, kind: AgentCommandKind) {
        #expect(AgentCommand(name: name, detail: detail)?.kind == kind)
    }
}
