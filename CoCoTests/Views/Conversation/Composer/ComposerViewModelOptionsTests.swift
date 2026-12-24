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
        vm.applyLiveSessionOptions(ACPSessionOptions(advertisesDynamicOptions: true), for: .antigravity)

        let sources = vm.modelBrowserSources
        #expect(sources.catalogues[.antigravity]?.isEmpty == true)
    }

    @Test("Invalidating live options clears stale errors and active session choice for that provider")
    func invalidateClearsStaleState() {
        let vm = ComposerViewModel(recipient: "CoCo")
        let selection = ModelSelection(provider: .antigravity, model: "live-model", effort: .high)
        vm.activeSessionSelection = selection
        vm.catalogueErrorByProvider[.antigravity] = "Rejected"
        vm.applyLiveSessionOptions(
            ACPSessionOptions(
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
