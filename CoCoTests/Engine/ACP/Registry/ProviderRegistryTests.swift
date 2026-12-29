#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct ProviderRegistryTests {

    private typealias Client = ConversationTurnIsolationTests.ScriptedFakeProviderClient

    private func registry(
        servers: [MCPServerConfig] = [],
        store  : MCPServerStore = MCPServerStore(fileURL: nil),
        secret : @escaping @Sendable (String) throws -> String = { $0 }
    ) -> ProviderRegistry {
        ProviderRegistry(
            profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "old")],
            mcpServers   : servers,
            profileStore : ProviderProfileStore(fileURL: nil),
            mcpStore     : store,
            clientFactory: { _, _, _ in Client(provider: .codex) },
            secret       : secret
        )
    }

    @Test("A profile saved during a turn waits for it, and applies to the next connection")
    func profileWaitsForTheTurn() async throws {
        let registry = registry()
        let turns    = [UUID(), UUID()]
        let first    = try await registry.connect(provider: .codex, for: turns[0])
        _ = try await registry.connect(provider: .codex, for: turns[1])

        try await registry.setProfile(ProviderProfile(provider: .codex, bridge: .acp, executable: "new"))
        #expect(await first.connectionState().isReady)
        #expect(await registry.profile(for: .codex)?.executable == "new")
        #expect(await registry.connectedProfile(for: .codex)?.executable == "old")
        // Trying the new settings would only reach the old agent.
        await #expect(throws: ProviderError.self) { try await registry.connect(provider: .codex) }

        await registry.endTurn(turns[0])
        #expect(await first.connectionState().isReady)
        await registry.endTurn(turns[1])
        #expect(await !first.connectionState().isReady)

        let next = try await registry.connect(provider: .codex)
        #expect(next as AnyObject !== first as AnyObject)
        #expect(await registry.connectedProfile(for: .codex)?.executable == "new")

        // With nobody answering it applies at once.
        await registry.resetProfile(for: .codex)
        #expect(await !next.connectionState().isReady)
    }

    @Test("A secret that cannot be read stops the session and names its server, never an empty value")
    func unreadableSecret() async throws {
        let id     = UUID()
        let ref    = KeychainSecretStore.referenceKey(for: id, field: "TOKEN")
        let server = MCPServerConfig(id: id, name: "Tracker", transport: .stdio(command: "x", args: [], env: ["TOKEN": ref, "MODE": "a"]))
        let all    = ProviderCapabilities(supportsMCPHTTP: true, supportsMCPSSE: true)

        let locked = registry(servers: [server]) { _ in throw KeychainSecretError.missing }
        let error  = await #expect(throws: ProviderError.self) {
            try await locked.effectiveMCPServers(for: .codex, projectID: nil, capabilities: all)
        }
        #expect(error?.localizedDescription.contains("Tracker") == true && error?.localizedDescription.contains("TOKEN") == true)

        let open = registry(servers: [server]) { _ in "value" }
        let given = try await open.effectiveMCPServers(for: .codex, projectID: nil, capabilities: all)
        #expect(given.map(\.transport) == [.stdio(command: "x", args: [], env: ["TOKEN": "value", "MODE": "a"])])

        // One that is off is not read.
        var off = server
        off.isEnabled = false
        let quiet = registry(servers: [off]) { _ in throw KeychainSecretError.missing }
        #expect(try await quiet.effectiveMCPServers(for: .codex, projectID: nil, capabilities: all).isEmpty)
    }

    @Test("A change is made to the servers as they are now, and is told when it could not be saved")
    func changesServers() async throws {
        let one = MCPServerConfig(name: "One", transport: .stdio(command: "x", args: [], env: [:]))
        let two = MCPServerConfig(name: "Two", transport: .stdio(command: "y", args: [], env: [:]))
        let registry = registry(servers: [one])
        try await registry.updateMCPServers { $0.append(two) }
        try await registry.updateMCPServers { $0.removeAll { $0.id == one.id } }
        #expect(await registry.currentMCPServers() == [two])

        // A folder that is a file has no room for it.
        let blocker = FileManager.default.temporaryDirectory.appending(path: "coco-registry-\(UUID().uuidString)")
        try Data().write(to: blocker)
        defer { try? FileManager.default.removeItem(at: blocker) }
        let stuck = self.registry(store: MCPServerStore(fileURL: blocker.appending(path: "mcp.json")))
        await #expect(throws: PreservedJSONFileError.self) { try await stuck.updateMCPServers { $0.append(two) } }
    }
}
#endif
