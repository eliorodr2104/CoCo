#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct OnboardingFooterActionTests {

    private func makeModel(phase: OnboardingViewModel.Phase) -> OnboardingViewModel {
        let model = OnboardingViewModel(
            services: .isolated(),
            stateURL: nil
        )
        model.phase = phase
        return model
    }

    private func makeModelWithFoundCLI() -> OnboardingViewModel {
        let model = makeModel(phase: .detail(.codex))
        model.profiles = ProviderProfile.defaultProfiles
        model.discoveryByProvider[.codex] = ProviderDiscoveryResult(
            provider    : .codex,
            bridge      : .codexCLI,
            displayName : "Codex CLI",
            executable  : "codex",
            resolvedPath: "/opt/homebrew/bin/codex",
            status      : .ready,
            loginStatus : .authenticated,
            loginHint   : "codex login"
        )
        return model
    }

    @Test("Each stage moves on to the next one")
    func stages() {
        #expect(makeModel(phase: .switcher).footerAction == .openWorkspace)
        #expect(makeModel(phase: .workspace).footerAction == .openAppearance)
        #expect(makeModel(phase: .theme).footerAction == .start)
        #expect(makeModel(phase: .switcher).isFooterActionEnabled)
    }

    @Test("The MCP list saves the server being written, and otherwise closes")
    func servers() throws {
        let model = makeModel(phase: .mcp)
        #expect(model.footerAction == .closeServers)

        model.openMCPEditor()
        #expect(model.footerAction == .closeServers)

        model.mcpDraft.endpoint = "npx server"
        #expect(model.footerAction == .saveServer(isNew: true))

        let server = MCPServerConfig(
            name     : "docs",
            transport: .stdio(command: "docs-mcp", args: [], env: [:]),
            isEnabled: true
        )
        model.configuredMCPServers = [server]
        model.openMCPEditor(server)
        #expect(model.footerAction == .saveServer(isNew: false))

        model.closeMCPEditor()
        #expect(model.footerAction == .closeServers)
    }

    @Test("A CLI that can be connected over ACP offers that before verifying, and asks before installing")
    func connect() {
        let model = makeModelWithFoundCLI()
        #expect(model.footerAction == .connectACP)

        model.connectWithACP(.codex)
        #expect(model.isACPInstallConfirmPresented)
        #expect(model.acpSetup(of: .codex) == .ready)

        model.adapterStateByProvider[.codex] = .installing
        #expect(model.footerAction == .connectingACP)
        #expect(!model.isFooterActionEnabled)

        model.adapterStateByProvider[.codex] = .switching
        #expect(model.footerAction == .connectingACP)

        // It can be tried again, and Connect asks anew.
        model.adapterStateByProvider[.codex] = .failed(message: "npm failed")
        #expect(model.footerAction == .connectACP)
    }

    @Test("Checking the CLI instead shows the check, which cannot be pressed again")
    func verifying() {
        let model = makeModelWithFoundCLI()
        model.handshakeByProvider[.codex] = .checking
        #expect(model.footerAction == .provider(.verifying))
        #expect(!model.isFooterActionEnabled)

        model.cancelRunningVerification()
        #expect(model.footerAction == .connectACP)
        #expect(model.isFooterActionEnabled)
    }

    @Test("There is a way out only while a check runs or a server is being written")
    func cancelling() {
        let model = makeModelWithFoundCLI()
        #expect(!model.canCancelFooterAction)

        model.handshakeByProvider[.codex] = .checking
        #expect(model.canCancelFooterAction)
        model.cancelFooterAction()
        #expect(model.footerAction == .connectACP)
        #expect(!model.canCancelFooterAction)

        model.phase = .mcp
        model.openMCPEditor()
        #expect(!model.canCancelFooterAction)
        model.mcpDraft.endpoint = "npx server"
        #expect(model.canCancelFooterAction)
        model.cancelFooterAction()
        #expect(!model.isMCPEditorOpen)
        #expect(model.footerAction == .closeServers)
    }

    @Test("An API provider waits for a key")
    func apiKey() {
        let model = makeModel(phase: .detail(.openRouter))
        model.savedAPIKeyProviders = []
        #expect(model.footerAction == .provider(.saveKey))
        #expect(!model.isFooterActionEnabled)

        model.apiKeyDrafts[.openRouter] = "key"
        #expect(model.isFooterActionEnabled)
    }
}
#endif
