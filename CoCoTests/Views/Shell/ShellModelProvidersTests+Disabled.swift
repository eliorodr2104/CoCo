#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// Agents the person turned off in Settings.
extension ShellModelProvidersTests {

    private func disable(_ provider: ModelProvider, _ isDisabled: Bool = true, in model: ShellModel) {
        model.services.setAgent(provider, isEnabled: !isDisabled)
        // As the window does when it changes.
        model.followDisabledProviders()
    }

    @Test("One that is off is not offered, looked for or not, and a server has a switch of its own")
    func disabledRule() {
        let all = ShellModel.offeredProviders(agents: nil, signedOut: [], servers: [:])
        #expect(ShellModel.offeredProviders(agents: nil, signedOut: [], disabled: [.codex], servers: [:]) == all.filter { $0 != .codex })
        var server = CLIProxyConfiguration()
        server.isEnabled     = true
        server.baseURLString = "https://one.example"
        #expect(ShellModel.offeredProviders(agents: [:], signedOut: [], disabled: [.ollama], servers: [.ollama: server]) == [.ollama])
    }

    @Test("Turned off, an agent leaves the picker and is not looked for; turned on again it is back")
    func disabledOverTime() async {
        let model    = model()
        let composer = model.conversation.composer
        await model.refreshProviders()
        #expect(composer.offeredProviders == [.claudeCode, .codex, .gemini])

        disable(.codex, in: model)
        #expect(composer.offeredProviders == [.claudeCode, .gemini])
        await model.refreshProviders()
        #expect(composer.offeredProviders == [.claudeCode, .gemini])
        #expect(model.agents?[.codex] == nil && model.agents?[.claudeCode] != nil)

        disable(.codex, false, in: model)
        #expect(await waitUntil { composer.offeredProviders == [.claudeCode, .codex, .gemini] })
    }

    @Test("A chat keeps its agent when it is turned off, and gets its answers; a new one starts with another")
    func disabledInAChat() async {
        let model    = model()
        let composer = model.conversation.composer
        ShellBench.openChat(in: FileManager.default.temporaryDirectory, of: model)
        await model.refreshProviders()
        await ask(.codex, in: model)
        let chat = model.conversation.conversationID
        #expect(model.sidebar.selectedThreadID == chat)

        disable(.codex, in: model)
        await model.refreshProviders()
        #expect(composer.modelSelection.provider == .codex)
        var answered: [UUID] = []
        let shell = model.conversation.onAnswered
        model.conversation.onAnswered = { id in
            answered.append(id)
            shell?(id)
        }
        await ask(.codex, in: model)
        #expect(answered == [chat])
        #expect(model.sidebar.project(holding: chat)?.threads.first { $0.id == chat }?.provider == .codex)

        composer.typedDraft = ""
        model.startNewThread()
        composer.selectModel(ModelSelection(provider: .codex, model: "m"))
        composer.typedDraft = "Half written"
        await model.refreshProviders()
        #expect(composer.modelSelection.provider == .codex)
        composer.typedDraft = ""
        await model.refreshProviders()
        #expect(composer.modelSelection.provider == .claudeCode)
    }

    @Test("Until the agents were looked for, a new chat keeps the one that is off: another may not be here")
    func disabledAtLaunch() async {
        let model    = model()
        let composer = model.conversation.composer
        ShellBench.openChat(in: FileManager.default.temporaryDirectory, of: model)
        composer.selectModel(ModelSelection(provider: .codex, model: "m"))
        model.services.setAgent(.codex, isEnabled: false)
        model.leaveDisabledProvider()
        #expect(composer.modelSelection.provider == .codex)
        await model.refreshProviders()
        #expect(composer.modelSelection.provider == .claudeCode)
    }

    @Test("A project does not bring back the agent it prefers")
    func disabledPreference() async throws {
        let model = model()
        ShellBench.openChat(in: FileManager.default.temporaryDirectory, of: model)
        await model.refreshProviders()
        model.conversation.composer.selectModel(ModelSelection(provider: .claudeCode, model: "m"))
        let project = try #require(model.sidebar.draftProjectID)
        model.services.setAgent(.codex, isEnabled: false)
        model.services.projectOverrides[project] = ProjectSettingsOverride(projectID: project, preferredProvider: .codex)
        model.applyPreferredProvider()
        #expect(model.conversation.composer.modelSelection.provider == .claudeCode)

        model.services.setAgent(.codex, isEnabled: true)
        model.applyPreferredProvider()
        #expect(model.conversation.composer.modelSelection.provider == .codex)
    }

    @Test("The agent a project prefers begins with a real model, now or once it tells them", arguments: [false, true])
    func preferredModel(isToldBefore: Bool) async throws {
        let model    = model()
        let composer = model.conversation.composer
        let told     = [ModelInfo(id: "default", efforts: []), ModelInfo(id: "opus", efforts: [.high])]
        ShellBench.openChat(in: FileManager.default.temporaryDirectory, of: model)
        await model.refreshProviders()
        let project = try #require(model.sidebar.draftProjectID)
        model.services.projectOverrides[project] = ProjectSettingsOverride(projectID: project, preferredProvider: .claudeCode)

        if isToldBefore { composer.showModels(told, of: .claudeCode) }
        model.applyPreferredProvider()
        #expect(composer.modelSelection.provider == .claudeCode)
        if !isToldBefore { composer.showModels(told, of: .claudeCode) }
        #expect(composer.modelSelection == ModelSelection(provider: .claudeCode, model: "opus", effort: .high))
    }
}
#endif
