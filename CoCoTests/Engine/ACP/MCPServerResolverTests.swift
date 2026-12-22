import Foundation
import Testing
@testable import CoCo

struct MCPServerResolverTests {

    @Test("Project override replaces matching global server ID and sorts by name")
    func mergesGlobalAndProjectOverrides() {
        let sharedID = UUID()
        let globalOnlyID = UUID()
        let projectOnlyID = UUID()

        let globalServer = MCPServerConfig(
            id: sharedID,
            name: "Zeta",
            transport: .stdio(command: "/usr/bin/env", args: ["old"], env: [:]),
            isEnabled: true
        )
        let projectOverride = MCPServerConfig(
            id: sharedID,
            name: "Zeta",
            transport: .stdio(command: "/usr/bin/env", args: ["new"], env: [:]),
            isEnabled: true
        )
        let globalOnly = MCPServerConfig(
            id: globalOnlyID,
            name: "Alpha",
            transport: .stdio(command: "node", args: ["server.js"], env: [:]),
            isEnabled: true
        )
        let projectOnly = MCPServerConfig(
            id: projectOnlyID,
            name: "Beta",
            transport: .http(url: URL(string: "https://example.com/mcp")!, headers: [:]),
            isEnabled: true
        )

        let resolved = MCPServerResolver.resolve(
            global: [globalServer, globalOnly],
            project: [projectOverride, projectOnly],
            bridge: .acp,
            capabilities: ACPAgentCapabilities(supportsMCPHTTP: true, supportsMCPSSE: true)
        )

        #expect(resolved.map(\.config.name) == ["Alpha", "Beta", "Zeta"])
        #expect(resolved[0].source == .global)
        #expect(resolved[0].isActive)
        #expect(resolved[1].source == .projectOverride)
        #expect(resolved[1].isActive)
        #expect(resolved[2].source == .projectOverride)
        #expect(resolved[2].isActive)
        if case .stdio(_, let args, _) = resolved[2].config.transport {
            #expect(args == ["new"])
        } else {
            Issue.record("Expected project override stdio transport for Zeta")
        }
    }

    @Test("Flags empty names, case-insensitive duplicate names, disabled servers, and invalid transports")
    func validatesServerEntries() {
        let emptyName = MCPServerConfig(
            name: "   ",
            transport: .stdio(command: "npx", args: [], env: [:])
        )
        let duplicateA = MCPServerConfig(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            name: "Docs",
            transport: .stdio(command: "docs-mcp", args: [], env: [:])
        )
        let duplicateB = MCPServerConfig(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            name: "docs",
            transport: .stdio(command: "docs-mcp-2", args: [], env: [:])
        )
        let disabled = MCPServerConfig(
            name: "Disabled",
            transport: .stdio(command: "disabled-mcp", args: [], env: [:]),
            isEnabled: false
        )
        let emptyCommand = MCPServerConfig(
            name: "EmptyCmd",
            transport: .stdio(command: "  ", args: [], env: [:])
        )
        let badURL = MCPServerConfig(
            name: "BadURL",
            transport: .http(url: URL(string: "ftp://example.com/mcp")!, headers: [:])
        )

        let resolved = MCPServerResolver.resolve(
            global: [emptyName, duplicateA, duplicateB, disabled, emptyCommand, badURL],
            project: [],
            bridge: .acp,
            capabilities: ACPAgentCapabilities(supportsMCPHTTP: true, supportsMCPSSE: true)
        )

        let byID = Dictionary(uniqueKeysWithValues: resolved.map { ($0.id, $0.state) })
        if case .invalid(let reason) = byID[emptyName.id] {
            #expect(reason == "Server name is empty.")
        } else {
            Issue.record("Expected invalid state for empty name")
        }

        let duplicateStates = [byID[duplicateA.id], byID[duplicateB.id]]
        #expect(duplicateStates.contains(.active))
        #expect(duplicateStates.contains(.invalid(reason: "Duplicate server name.")))

        #expect(byID[disabled.id] == .disabled)
        #expect(byID[emptyCommand.id] == .invalid(reason: "Stdio command cannot be empty."))
        #expect(byID[badURL.id] == .invalid(reason: "Endpoint URL must use http or https with a host."))
    }

    @Test("Marks servers unsupported for codexCLI bridge and unadvertised HTTP/SSE capabilities")
    func respectsBridgeAndCapabilities() {
        let stdio = MCPServerConfig(
            name: "Stdio",
            transport: .stdio(command: "mcp", args: [], env: [:])
        )
        let http = MCPServerConfig(
            name: "HTTP",
            transport: .http(url: URL(string: "https://example.com/http")!, headers: [:])
        )
        let sse = MCPServerConfig(
            name: "SSE",
            transport: .sse(url: URL(string: "https://example.com/sse")!, headers: [:])
        )

        let codexResolved = MCPServerResolver.resolve(
            global: [stdio, http, sse],
            project: [],
            bridge: .codexCLI,
            capabilities: ACPAgentCapabilities(supportsMCPHTTP: true, supportsMCPSSE: true)
        )
        for server in codexResolved {
            #expect(
                server.state == .unsupported(reason: "Codex CLI bridge does not inject session MCP configs.")
            )
        }

        let limitedResolved = MCPServerResolver.resolve(
            global: [stdio, http, sse],
            project: [],
            bridge: .acp,
            capabilities: ACPAgentCapabilities(supportsMCPHTTP: false, supportsMCPSSE: false)
        )
        let byID = Dictionary(uniqueKeysWithValues: limitedResolved.map { ($0.id, $0.state) })
        #expect(byID[stdio.id] == .active)
        #expect(byID[http.id] == .unsupported(reason: "Agent does not advertise HTTP MCP support."))
        #expect(byID[sse.id] == .unsupported(reason: "Agent does not advertise SSE MCP support."))
    }
}
