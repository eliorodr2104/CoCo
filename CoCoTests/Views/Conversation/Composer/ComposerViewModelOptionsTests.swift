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

    // MARK: - The model of a new chat

    private static let told = [
        ModelInfo(id: "", efforts: []),
        ModelInfo(id: "default", efforts: [.low]),
        ModelInfo(id: "a", efforts: [.low, .high], defaultEffort: .high),
        ModelInfo(id: "b", efforts: [.low, .medium, .max]),
    ]

    /// A new chat with an agent that has yet to tell its models, and how often its draft was told to have changed.
    private func newChat(_ selection: ModelSelection = ModelSelection(provider: .claudeCode, model: "")) -> (vm: ComposerViewModel, changes: () -> Int) {
        final class Count { var value = 0 }
        let count = Count()
        let vm    = ComposerViewModel(recipient: "CoCo", modelSelection: selection)
        vm.onDraftChanged = { count.value += 1 }
        return (vm, { count.value })
    }

    @Test("A new chat gets the model its agent is on, or else the first real one, where that one starts", arguments: [
        (nil, "a", ReasoningEffort.high), ("b", "b", .medium), ("default", "a", .high), ("", "a", .high), ("gone", "a", .high),
    ], [false, true])
    func preselects(_ expected: (current: String?, model: String, effort: ReasoningEffort), bySession: Bool) {
        let (vm, changes) = newChat()
        if bySession {
            vm.applyLiveSessionOptions(ProviderSessionOptions(modelID: expected.current, availableModels: Self.told), for: .claudeCode)
        } else {
            vm.showModels(Self.told, of: .claudeCode, current: expected.current)
        }
        #expect(vm.modelSelection == ModelSelection(provider: .claudeCode, model: expected.model, effort: expected.effort))
        #expect(changes() == 0)
        // What another agent tells is not for it.
        vm.showModels([ModelInfo(id: "other", efforts: [])], of: .codex, current: "other")
        #expect(vm.modelSelection.model == expected.model)
    }

    @Test("What somebody chose stays, whatever is told later")
    func keepsWhatWasChosen() {
        let chosen        = ModelSelection(provider: .claudeCode, model: "mine", effort: .low)
        let (vm, changes) = newChat(chosen)
        vm.showModels(Self.told, of: .claudeCode, current: "b")
        #expect(vm.modelSelection == chosen)

        // Also when it is the one the chat was given.
        vm.selectModel(ModelSelection(provider: .claudeCode, model: ""))
        #expect(vm.modelSelection.model == "b")
        vm.selectModel(vm.modelSelection)
        vm.applyLiveSessionOptions(ProviderSessionOptions(modelID: "a", availableModels: Self.told), for: .claudeCode)
        #expect(vm.modelSelection.model == "b" && changes() == 0)
    }

    @Test("The session of the chat knows better than the first of a list, until something is written")
    func followsTheSession() {
        let (vm, _) = newChat()
        vm.showModels(Self.told, of: .claudeCode)
        #expect(vm.modelSelection.model == "a")
        let onB = ProviderSessionOptions(modelID: "b", availableModels: Self.told)
        vm.applyLiveSessionOptions(onB, for: .claudeCode)
        #expect(vm.modelSelection == ModelSelection(provider: .claudeCode, model: "b", effort: .medium))

        vm.draft = "Hello"
        #expect(vm.takeDraft()?.modelSelection?.model == "b")
        vm.applyLiveSessionOptions(ProviderSessionOptions(modelID: "a", availableModels: Self.told), for: .claudeCode)
        #expect(vm.modelSelection.model == "b")
    }

    @Test("An effort and a permission mode chosen before there was a model stay, where the model takes the effort", arguments: [
        (ReasoningEffort.low, ReasoningEffort.low), (.ultra, .high),
    ])
    func keepsWhatWasChosenBefore(effort: ReasoningEffort, given: ReasoningEffort) {
        let (vm, _) = newChat(ModelSelection(provider: .claudeCode, model: "", effort: effort, permissionMode: "plan"))
        vm.showModels(Self.told, of: .claudeCode)
        #expect(vm.modelSelection == ModelSelection(provider: .claudeCode, model: "a", effort: given, permissionMode: "plan"))
    }

    @Test("With no model to give, a new chat goes on without one and can be sent")
    func nothingToPreselect() {
        let (vm, changes) = newChat()
        let without       = vm.modelSelection
        vm.showModels([], of: .claudeCode)
        vm.noteUnlisted(.claudeCode, because: .timeout(method: "session/new"))
        vm.applyLiveSessionOptions(ProviderSessionOptions(modelID: "a", advertisesDynamicOptions: true), for: .claudeCode)
        vm.showModels(Array(Self.told.prefix(2)), of: .claudeCode, current: "default")
        #expect(vm.modelSelection == without && changes() == 0)
        vm.draft = "Hello"
        #expect(vm.canSend && vm.takeDraft()?.modelSelection == without)
    }

    @Test("A chat that began without a model goes on without, and the next new one gets the agent's")
    func leavesOldChatsAlone() {
        let (vm, _) = newChat()
        var isNew   = false
        vm.isNewChat = { isNew }
        // Its session is on a model of its own, which is no sign of where others begin.
        vm.applyLiveSessionOptions(ProviderSessionOptions(modelID: "b", availableModels: Self.told), for: .claudeCode)
        vm.selectModel(vm.modelSelection)
        #expect(vm.modelSelection.model.isEmpty)

        isNew = true
        vm.applyDraft(ThreadDraft(modelSelection: ModelSelection(provider: .claudeCode, model: "")))
        #expect(vm.modelSelection.model == "a")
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
}
