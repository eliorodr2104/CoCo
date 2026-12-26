import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("ComposerViewModel live session options")
struct ComposerViewModelOptionsTests {

    @Test("Captures model selection when queueing a draft")
    func capturesSelectionOnQueue() {
        let vm = ComposerViewModel(recipient: "CoCo")
        vm.isAnswering = true
        vm.modelSelection = ModelSelection(provider: .codex, model: "gpt-5.4", effort: .high)
        vm.draft = "First task"

        let queued = vm.enqueueCurrentDraft()
        vm.modelSelection = ModelSelection(provider: .claudeCode, model: "claude-opus-4-6", effort: .medium)

        #expect(queued?.modelSelection == ModelSelection(provider: .codex, model: "gpt-5.4", effort: .high))
        #expect(vm.queue.first?.modelSelection?.provider == .codex)
    }

    @Test("A waiting message taken back to be edited keeps its model, and the one chosen since returns after it", arguments: [false, true])
    func editKeepsTheModel(isWritingAnother: Bool) {
        let vm    = ComposerViewModel(recipient: "CoCo")
        let first = ModelSelection(provider: .codex, model: "gpt-5.4", effort: .high)
        let later = ModelSelection(provider: .claudeCode, model: "claude-opus-4-6", effort: .medium)
        vm.selectModel(first)
        vm.draft = "First task"
        let queued = vm.enqueueCurrentDraft()
        vm.selectModel(later)
        if isWritingAnother { vm.draft = "Another" }

        vm.editOutgoing(id: queued?.id ?? UUID())
        #expect(vm.modelSelection == first)
        #expect(vm.queue.map(\.modelSelection) == (isWritingAnother ? [later] : []))
        vm.draft = "First task, better"
        #expect(vm.takeDraft()?.modelSelection == first)
        #expect(vm.modelSelection == later)
    }

    @Test("Dynamic options with no listed models show empty catalogue without inventing IDs")
    func emptyDynamicOptionsDoNotInventModels() {
        let vm = ComposerViewModel(recipient: "CoCo")
        vm.applyLiveSessionOptions(ProviderSessionOptions(advertisesDynamicOptions: true), for: .antigravity)

        let sources = vm.modelBrowserSources
        #expect(sources.catalogues[.antigravity]?.isEmpty == true)
    }

    @Test("A permission mode stays with its agent, and the one sessions begin in is no choice")
    func choosesAPermissionMode() {
        let vm = ComposerViewModel(recipient: "CoCo", modelSelection: ModelSelection(provider: .codex, model: "a", effort: .high))
        #expect(vm.permissionModes == nil)
        vm.permissionModesByProvider[.codex] = .codex
        vm.selectPermissionMode("untrusted")
        #expect(vm.modelSelection == ModelSelection(provider: .codex, model: "a", effort: .high, permissionMode: "untrusted"))

        let model = ModelInfo(id: "b", efforts: [.high])
        #expect(ComposerModelChoice.selection(choosing: model, of: .codex, from: vm.modelSelection).permissionMode == "untrusted")
        #expect(ComposerModelChoice.selection(choosing: model, of: .claudeCode, from: vm.modelSelection).permissionMode == nil)

        // An agent without modes cannot keep it, and it can be taken back.
        vm.applyLiveSessionOptions(ProviderSessionOptions(), for: .codex)
        vm.selectPermissionMode(vm.permissionModes?.offered.first?.id ?? "?")
        #expect(vm.modelSelection.permissionMode == nil && vm.permissionModes == nil)

        vm.applyLiveSessionOptions(ProviderSessionOptions(permissionModes: .codex), for: .codex)
        vm.selectPermissionMode("untrusted")
        vm.selectPermissionMode("on-request")
        #expect(vm.modelSelection.permissionMode == nil)
    }

    @Test("The modes of Claude and Codex are there before the first message, and what a session said is kept")
    func offersModesBeforeASession() async {
        let chat = ConversationViewModel(
            conversationID  : UUID(),
            source          : InMemoryConversationSource(),
            workspace       : SystemWorkspaceOpening(),
            acpRegistry     : ProviderRegistry(),
            permissionPolicy: ProviderPermissionPolicy(storageURL: nil)
        )
        for (provider, modes) in [(ModelProvider.claudeCode, PermissionModes.claude), (.codex, .codex), (.antigravity, nil)] {
            chat.composer.selectModel(ModelSelection(provider: provider, model: ""))
            await chat.offerPermissionModes()
            #expect(chat.composer.permissionModes == modes)
        }
        let told = PermissionModes(offered: [PermissionMode(id: "x", title: "X")], initial: "x")
        chat.composer.applyLiveSessionOptions(ProviderSessionOptions(permissionModes: told), for: .antigravity)
        await chat.offerPermissionModes()
        #expect(chat.composer.permissionModes == told)
    }

    @Test("Invalidating live options clears stale errors and active session choice for that provider")
    func invalidateClearsStaleState() {
        let vm = ComposerViewModel(recipient: "CoCo")
        let selection = ModelSelection(provider: .antigravity, model: "live-model", effort: .high)
        vm.activeSessionSelection = selection
        vm.catalogueErrorByProvider[.antigravity] = "Rejected"
        vm.applyLiveSessionOptions(
            ProviderSessionOptions(
                modelID: "live-model",
                availableModels: [ModelInfo(id: "live-model", title: "Live Model", efforts: [.high])],
                advertisesDynamicOptions: true
            ),
            for: .antigravity
        )
        vm.catalogueErrorByProvider[.antigravity] = "Rejected"

        vm.invalidateLiveOptions(for: .antigravity)

        #expect(vm.liveOptionsByProvider[.antigravity] == nil)
        #expect(vm.catalogueErrorByProvider[.antigravity] == nil)
        #expect(vm.activeSessionSelection == nil)
    }

    @Test("Disabled models filter live and fallback catalogues while retaining the empty choice")
    func disabledModelsFilterCatalogues() {
        let vm = ComposerViewModel(recipient: "CoCo", catalogues: [
            .codex: [ModelInfo(id: "", title: "Any", efforts: []), ModelInfo(id: "live", title: "Live", efforts: [.medium])]
        ])
        vm.disabledModelsByProvider = [
            .codex: ["live"],
            .claudeCode: ["claude-opus-4-6"]
        ]
        vm.applyLiveSessionOptions(
            ProviderSessionOptions(availableModels: [
                ModelInfo(id: "", title: "Any", efforts: []), ModelInfo(id: "live", title: "Live", efforts: [.medium])
            ], advertisesDynamicOptions: true),
            for: .codex
        )

        #expect(vm.effectiveCatalogues[.codex]?.map(\.id) == [""])
        #expect(vm.modelBrowserSources.catalogues[.codex]?.map(\.id) == [""])
        #expect(vm.modelBrowserSources.hasDisabledModels[.codex] == true)
        #expect(vm.effectiveCatalogues[.claudeCode]?.contains { $0.id == "" } == true)
        #expect(vm.effectiveCatalogues[.claudeCode]?.contains { $0.id == "claude-opus-4-6" } == false)
        #expect(vm.effectiveCatalogues[.claudeCode]?.isEmpty == false)
        #expect(vm.modelBrowserSources.hasDisabledModels[.claudeCode] == true)
    }
}
