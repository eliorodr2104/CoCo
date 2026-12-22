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
