#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct OnboardingViewModelMCPTests {

    /// Servers stay in memory: nothing reaches the ones configured on this Mac, or its Keychain.
    private func makeModel() -> OnboardingViewModel {
        OnboardingViewModel(
            services: AppServices(mcpStore: MCPServerStore(fileURL: nil)),
            stateURL: nil
        )
    }

    @Test("The MCP screen belongs to Workspace & Tools, goes back to it, and never moves the progress")
    func navigation() {
        let model = makeModel()
        model.handshakeByProvider[.ollama] = .ready(agentName: nil)
        model.goToWorkspace()
        let completed = model.completedStageCount

        model.goToMCP()
        #expect(model.phase == .mcp)
        #expect(model.currentStage == .workspace)
        #expect(model.completedStageCount == completed)

        model.goBack()
        #expect(model.phase == .workspace)
        model.goBack()
        #expect(model.phase == .switcher)
    }

    @Test("A server is added, switched off, edited in place and removed, in the shared registry too")
    func lifecycle() async throws {
        let model    = makeModel()
        let registry = model.services.acpRegistry

        model.mcpDraft.endpoint = "npx -y @playwright/mcp"
        #expect(await model.saveMCPDraft())
        #expect(model.mcpDraft.isEmpty)
        let added = try #require(model.configuredMCPServers.first)
        #expect(added.name == "playwright")
        #expect(await registry.currentMCPServers() == [added])

        await model.toggleMCPServer(added.id)
        let disabled = try #require(model.configuredMCPServers.first)
        #expect(!disabled.isEnabled)

        model.goToMCP()
        model.openMCPEditor(disabled)
        model.mcpDraft.name = "Browser"
        #expect(await model.saveMCPDraft())
        #expect(!model.isMCPEditorOpen)
        let edited = try #require(model.configuredMCPServers.first)
        #expect(model.configuredMCPServers.count == 1)
        #expect(edited.id == added.id)
        #expect(edited.name == "Browser")
        #expect(!edited.isEnabled)

        await model.removeMCPServer(edited)
        #expect(model.configuredMCPServers.isEmpty)
        #expect(await registry.currentMCPServers().isEmpty)
    }

    @Test("One row is open at a time, cancelling drops what it holds, and leaving the screen keeps it")
    func inlineEditor() throws {
        let model  = makeModel()
        let server = MCPServerConfig(name: "Other", transport: .stdio(command: "other", args: [], env: [:]))

        model.goToMCP()
        #expect(!model.isMCPEditorOpen)
        model.openMCPEditor()
        model.mcpDraft.endpoint = "npx -y @playwright/mcp"

        model.goBack()
        model.goToMCP()
        #expect(!model.isMCPEditorOpen)
        model.openMCPEditor()
        #expect(model.mcpDraft.endpoint == "npx -y @playwright/mcp")

        model.openMCPEditor(server)
        #expect(model.mcpDraft == MCPServerDraft(editing: server))
        model.closeMCPEditor()
        #expect(!model.isMCPEditorOpen)
        #expect(model.mcpDraft.isEmpty)
    }

    @Test("Switching a server off while its row is open survives saving the row")
    func toggleWhileEditing() async throws {
        let model = makeModel()
        model.mcpDraft.endpoint = "npx -y @playwright/mcp"
        #expect(await model.saveMCPDraft())
        let added = try #require(model.configuredMCPServers.first)

        model.openMCPEditor(added)
        await model.toggleMCPServer(added.id)
        model.mcpDraft.name = "Browser"
        #expect(await model.saveMCPDraft())
        #expect(model.configuredMCPServers.first?.name == "Browser")
        #expect(model.configuredMCPServers.first?.isEnabled == false)
    }

    @Test("A refused server keeps the form and says why, until the form changes")
    func refusal() async {
        let model = makeModel()
        model.openMCPEditor()
        model.mcpDraft.endpoint = "ftp://example.com"
        #expect(await !model.saveMCPDraft())
        #expect(model.isMCPEditorOpen)
        #expect(model.mcpProblem == .endpointInvalid)
        #expect(model.configuredMCPServers.isEmpty)

        model.mcpDraft.endpoint = "https://example.com"
        #expect(model.mcpProblem == nil)
    }

    @Test("Saving keeps servers added elsewhere in the meantime")
    func keepsServersFromSettings() async throws {
        let model = makeModel()
        await model.services.restoration?.value
        let other = MCPServerConfig(name: "Other", transport: .stdio(command: "other", args: [], env: [:]))
        try await model.services.acpRegistry.setMCPServers([other])

        model.mcpDraft.endpoint = "npx -y @playwright/mcp"
        #expect(await model.saveMCPDraft())
        #expect(model.configuredMCPServers.map(\.name) == ["Other", "playwright"])
    }
}
#endif
