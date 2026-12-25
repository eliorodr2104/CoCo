#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@Suite("MCP server reach")
struct MCPServerReachTests {

    private let local  = MCPServerConfig(name: "Files", transport: .stdio(command: "npx", args: ["-y", "files"], env: ["TOKEN": "x"]))
    private let remote = MCPServerConfig(name: "Issues", transport: .http(url: URL(string: "https://example.com/mcp")!, headers: [:]))

    @Test("A command is for the agents that take servers from CoCo")
    func command() {
        let reach = MCPServerReach(of: local, in: [local, remote])
        #expect(reach.agents.map(\.state) == [.usable, .usable, .usable])
        #expect(reach.summary == "3 of 3 agents")
    }

    @Test("An address promises no more than an agent may support")
    func address() {
        let reach = MCPServerReach(of: remote, in: [local, remote])
        #expect(reach.agents.map(\.state) == [.ifSupported("HTTP"), .usable, .usable])
        #expect(reach.summary == "Up to 3 of 3 agents")
    }

    @Test("Codex takes no SSE server, and that is said")
    func events() {
        let events = MCPServerConfig(name: "Events", transport: .sse(url: URL(string: "https://example.com/sse")!, headers: [:]))
        let reach  = MCPServerReach(of: events, in: [events])
        #expect(reach.agents.map(\.state) == [.ifSupported("SSE"), .usable, .unsupported("SSE")])
        #expect(reach.agents.last?.words == "Can’t use SSE servers")
        #expect(reach.summary == "Up to 2 of 3 agents")
    }

    @Test("One that is off, or cannot be used at all, says so")
    func off() {
        var off = local
        off.isEnabled = false
        #expect(MCPServerReach(of: off, in: [off]).summary == "Off")

        let twin  = MCPServerConfig(id: UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF")!, name: "Files", transport: local.transport)
        let reach = MCPServerReach(of: twin, in: [local, twin])
        #expect(reach.summary == "Needs attention")
        #expect(reach.agents.first?.words == "Duplicate server name.")
    }

    @Test("What it runs is told in full, and its values by name alone")
    func words() {
        #expect(local.transport.endpointText == "npx -y files")
        #expect(local.transport.valueNames == ["TOKEN"])
        #expect(remote.transport.endpointText == "https://example.com/mcp")
        #expect([local, remote].map(\.transport.kindTitle) == ["Local", "HTTP"])
    }
}
#endif
