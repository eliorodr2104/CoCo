import CoreGraphics
import Foundation
import Observation

/// ComposerViewModel owns the presentation state and pure editing intents for one conversation composer.
///
/// It holds no platform UI handles and performs no file or network I/O. File metadata reads and
/// persistence stay with the caller or composition root.
@Observable
@MainActor
final class ComposerViewModel {

    let recipient: String
    let defaultModelSelection: ModelSelection

    var draft                : String = ""
    var draftQuote           : MessageQuote?
    var attachments          : [MessageAttachment] = []
    var attachmentNotice     : String?
    var queue                : [QueuedDraft] = []
    var shownQueuedIndex     : Int = 0
    var waitingSteered       : [QueuedDraft] = []
    var shownSteeredIndex    : Int = 0
    var canAnswer            : Bool = true
    var isAnswering          : Bool = false
    var focusRequest         : Int = 0
    var height               : CGFloat = 104
    var isFileImporterVisible: Bool = false
    var modelSelection       : ModelSelection
    var offeredProviders     : [ModelProvider]
    var catalogues           : [ModelProvider: [ModelInfo]]
    var liveOptionsByProvider: [ModelProvider: ACPSessionOptions] = [:]
    var activeSessionSelection: ModelSelection?
    var waitingProviders     : Set<ModelProvider> = []
    var catalogueErrorByProvider: [ModelProvider: String] = [:]
    var isBrowsingModels     : Bool = false {
        didSet {
            if isBrowsingModels {
                isBrowsingProjects = false
            }
        }
    }
    var modelButtonFrame     : CGRect = .zero
    var isBrowsingProjects   : Bool = false {
        didSet {
            if isBrowsingProjects {
                isBrowsingModels = false
            }
        }
    }
    var projectButtonFrame   : CGRect = .zero

    /// Called when pending queues or editable drafts are mutated by user/dispatch actions.
    /// Never called during `applyDraft(_:)` restoration.
    var onDraftChanged: (() -> Void)?

    init(
        recipient       : String,
        canAnswer       : Bool = true,
        modelSelection  : ModelSelection = .default,
        offeredProviders: [ModelProvider] = ModelProvider.allCases,
        catalogues      : [ModelProvider: [ModelInfo]] = ComposerViewModel.defaultCatalogues
    ) {
        self.recipient        = recipient
        self.defaultModelSelection = modelSelection
        self.canAnswer        = canAnswer
        self.modelSelection   = modelSelection
        self.offeredProviders = offeredProviders
        self.catalogues       = catalogues
    }

    var modelBrowserSources: ComposerModelBrowser.Sources {
        ComposerModelBrowser.Sources(
            selection      : modelSelection,
            offered        : offeredProviders,
            catalogues     : effectiveCatalogues,
            waiting        : Array(waitingProviders),
            activeSelection: activeSessionSelection,
            errors         : catalogueErrorByProvider
        )
    }

    private var effectiveCatalogues: [ModelProvider: [ModelInfo]] {
        var resolved = catalogues
        for (provider, options) in liveOptionsByProvider {
            if !options.availableModels.isEmpty {
                resolved[provider] = options.availableModels
            } else if options.advertisesDynamicOptions {
                // Agent advertises dynamic options with no listed models: do not invent IDs.
                resolved[provider] = []
            }
        }
        return resolved
    }

    func applyLiveSessionOptions(
        _ options   : ACPSessionOptions,
        for provider: ModelProvider
    ) {
        liveOptionsByProvider[provider] = options
        waitingProviders.remove(provider)
        if !options.availableModels.isEmpty {
            catalogues[provider] = options.availableModels
        }
        catalogueErrorByProvider.removeValue(forKey: provider)
    }

    func invalidateLiveOptions(for provider: ModelProvider) {
        liveOptionsByProvider.removeValue(forKey: provider)
        catalogueErrorByProvider.removeValue(forKey: provider)
        if activeSessionSelection?.provider == provider {
            activeSessionSelection = nil
        }
    }

    /// Updates the selected provider, model, and effort and closes the model popover.
    func selectModel(_ next: ModelSelection) {
        modelSelection = next
        catalogueErrorByProvider.removeValue(forKey: next.provider)
        isBrowsingModels = false
    }

    /// Captures the editable draft fields and pending queues for per-thread isolation without mutating the composer.
    func captureDraft() -> ThreadDraft {
        ThreadDraft(
            text          : draft,
            quote         : draftQuote,
            attachments   : attachments,
            modelSelection: modelSelection,
            queue         : queue.isEmpty ? nil : queue,
            waitingSteered: waitingSteered.isEmpty ? nil : waitingSteered
        )
    }

    /// Restores a thread's saved draft and pending queues, resetting live model state and page indices.
    func applyDraft(_ saved: ThreadDraft) {
        draft              = saved.text
        draftQuote         = saved.quote
        attachments        = saved.attachments
        modelSelection     = saved.modelSelection ?? defaultModelSelection
        queue              = saved.queue ?? []
        waitingSteered     = saved.waitingSteered ?? []
        shownQueuedIndex   = 0
        shownSteeredIndex  = 0
        liveOptionsByProvider.removeAll()
        waitingProviders.removeAll()
        catalogueErrorByProvider.removeAll()
        activeSessionSelection = nil
        attachmentNotice   = nil
        isBrowsingModels   = false
        isBrowsingProjects = false
    }

    nonisolated static let defaultCatalogues: [ModelProvider: [ModelInfo]] = [
        .antigravity: [
            ModelInfo(
                id           : "antigravity-pro",
                title        : "Antigravity Pro",
                efforts      : [.low, .medium, .high],
                defaultEffort: .high,
                contextWindow: 1_000_000
            ),
            ModelInfo(
                id           : "antigravity-flash",
                title        : "Antigravity Flash",
                efforts      : [.low, .medium, .high],
                defaultEffort: .low,
                contextWindow: 1_000_000
            ),
        ],
        .openRouter: [
            ModelInfo(
                id           : "google/gemma-3-27b-it:free",
                title        : "Google: Gemma 3 27B",
                efforts      : [],
                contextWindow: 128_000
            ),
            ModelInfo(
                id           : "meta-llama/llama-3.3-70b-instruct:free",
                title        : "Meta: Llama 3.3 70B",
                efforts      : [],
                contextWindow: 128_000
            ),
        ],
        .codex: [
            ModelInfo(
                id           : "gpt-5.4",
                title        : "GPT-5.4",
                efforts      : ReasoningEffort.allCases,
                defaultEffort: .medium,
                contextWindow: 256_000
            ),
            ModelInfo(
                id           : "gpt-5.4-mini",
                title        : "GPT-5.4 Mini",
                efforts      : [.low, .medium, .high],
                defaultEffort: .medium,
                contextWindow: 256_000
            ),
        ],
        .openAIAPI: [
            ModelInfo(
                id           : "gpt-5.4",
                title        : "GPT-5.4 (API)",
                efforts      : ReasoningEffort.allCases,
                defaultEffort: .medium,
                contextWindow: 256_000
            ),
            ModelInfo(
                id           : "gpt-5.4-mini",
                title        : "GPT-5.4 Mini (API)",
                efforts      : [.low, .medium, .high],
                defaultEffort: .medium,
                contextWindow: 256_000
            ),
        ],
        .claudeCode: [
            ModelInfo(
                id           : "claude-opus-4-6",
                title        : "Opus 4.6",
                efforts      : [.low, .medium, .high, .xhigh, .max],
                defaultEffort: .high,
                contextWindow: 200_000
            ),
            ModelInfo(
                id           : "claude-sonnet-4-6",
                title        : "Sonnet 4.6",
                efforts      : [.low, .medium, .high, .xhigh, .max],
                defaultEffort: .medium,
                contextWindow: 200_000
            ),
            ModelInfo(
                id           : "claude-haiku-4-5",
                title        : "Haiku 4.5",
                efforts      : [.low, .medium, .high],
                defaultEffort: .medium,
                contextWindow: 200_000
            ),
        ],
        .anthropic: [
            ModelInfo(
                id           : "claude-opus-4-6",
                title        : "Claude Opus 4.6",
                efforts      : [.low, .medium, .high, .xhigh, .max],
                defaultEffort: .high,
                contextWindow: 200_000
            ),
            ModelInfo(
                id           : "claude-sonnet-4-6",
                title        : "Claude Sonnet 4.6",
                efforts      : [.low, .medium, .high, .xhigh, .max],
                defaultEffort: .medium,
                contextWindow: 200_000
            ),
            ModelInfo(
                id           : "claude-haiku-4-5",
                title        : "Claude Haiku 4.5",
                efforts      : [.low, .medium, .high],
                defaultEffort: .medium,
                contextWindow: 200_000
            ),
        ],
        .gemini: [
            ModelInfo(
                id           : "gemini-2.5-pro",
                title        : "Gemini 2.5 Pro",
                efforts      : [.low, .medium, .high],
                defaultEffort: .medium,
                contextWindow: 1_000_000
            ),
            ModelInfo(
                id           : "gemini-2.5-flash",
                title        : "Gemini 2.5 Flash",
                efforts      : [.low, .medium, .high],
                defaultEffort: .low,
                contextWindow: 1_000_000
            ),
        ],
        .ollama: [
            ModelInfo(
                id     : "qwen3:14b",
                title  : "qwen3:14b",
                efforts: [.low, .high]
            ),
            ModelInfo(
                id     : "llama3.3:latest",
                title  : "llama3.3:latest",
                efforts: [.low, .high]
            ),
        ],
    ]

    var hasText: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasContent: Bool {
        hasText || !attachments.isEmpty
    }

    var canSend: Bool {
        canAnswer && !isAnswering && hasContent
    }

    var canQueue: Bool {
        canAnswer && isAnswering && hasContent
    }

    var canSteer: Bool {
        canQueue && hasText && attachments.isEmpty
    }

    var placeholder: String {
        canAnswer
            ? "Message \(recipient)"
            : "Choose a model before messaging \(recipient)."
    }

    /// Consumes the current draft, quote, and attachments and resets the editing state.
    func takeDraft() -> QueuedDraft? {
        guard let taken = consumeEditableDraft() else { return nil }

        onDraftChanged?()
        return taken
    }

    private func consumeEditableDraft() -> QueuedDraft? {
        let trimmedText = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty || !attachments.isEmpty else { return nil }

        let taken = QueuedDraft(
            text          : trimmedText,
            attachments   : attachments,
            quote         : draftQuote,
            modelSelection: modelSelection
        )
        draft              = ""
        draftQuote         = nil
        attachments        = []
        isBrowsingProjects = false
        return taken
    }

    /// Returns the queued draft currently shown in the queue strip without removing it.
    func shownQueuedItem() -> QueuedDraft? {
        guard queue.indices.contains(shownQueuedIndex) else { return nil }
        return queue[shownQueuedIndex]
    }

    /// Returns the steered draft currently shown in the steer strip without removing it.
    func shownSteeredItem() -> QueuedDraft? {
        guard waitingSteered.indices.contains(shownSteeredIndex) else { return nil }
        return waitingSteered[shownSteeredIndex]
    }

    /// Appends the current draft to the pending queue and clears the editing fields.
    @discardableResult
    func enqueueCurrentDraft() -> QueuedDraft? {
        guard let queued = consumeEditableDraft() else { return nil }

        queue.append(queued)
        clampQueuedIndex()
        onDraftChanged?()
        return queued
    }

    /// Removes and returns the oldest queued draft for automatic dispatch after a turn ends.
    func takeFirstQueued() -> QueuedDraft? {
        guard let next = removeQueued(at: 0) else { return nil }

        onDraftChanged?()
        return next
    }

    /// Removes and returns the queued draft currently shown in the queue strip.
    func takeShownQueued() -> QueuedDraft? {
        guard let removed = removeQueued(at: shownQueuedIndex) else { return nil }

        onDraftChanged?()
        return removed
    }

    /// Removes and returns the queued draft matching `id`, if still present.
    @discardableResult
    func removeQueued(id: UUID) -> QueuedDraft? {
        guard let index = queue.firstIndex(where: { $0.id == id }),
              let removed = removeQueued(at: index) else { return nil }

        onDraftChanged?()
        return removed
    }

    /// Moves the currently shown queued draft back into the editor and focuses the field.
    func editShownQueued() {
        guard let item = removeQueued(at: shownQueuedIndex) else { return }

        draft       = item.text
        draftQuote  = item.quote
        attachments = item.attachments
        requestFocus()
        onDraftChanged?()
    }

    /// Discards the queued draft currently shown in the queue strip.
    func dropShownQueued() {
        guard removeQueued(at: shownQueuedIndex) != nil else { return }

        onDraftChanged?()
    }

    /// Selects a valid page index inside the queue strip.
    func selectQueuedPage(_ page: Int) {
        guard queue.indices.contains(page) else { return }

        shownQueuedIndex = page
    }

    /// Moves the current text-only draft into the steering strip so it runs ahead of queued drafts.
    @discardableResult
    func steerCurrentDraft() -> QueuedDraft? {
        guard canSteer, let steered = consumeEditableDraft() else { return nil }

        waitingSteered.append(steered)
        shownSteeredIndex = max(0, waitingSteered.count - 1)
        onDraftChanged?()
        return steered
    }

    /// Removes and returns the oldest steered draft waiting to join next.
    func takeFirstSteered() -> QueuedDraft? {
        guard let next = removeSteered(at: 0) else { return nil }

        onDraftChanged?()
        return next
    }

    /// Removes and returns the steered draft currently shown in the steer strip.
    func takeShownSteered() -> QueuedDraft? {
        guard let removed = removeSteered(at: shownSteeredIndex) else { return nil }

        onDraftChanged?()
        return removed
    }

    /// Removes and returns the steered draft matching `id`, if still present.
    @discardableResult
    func removeSteered(id: UUID) -> QueuedDraft? {
        guard let index = waitingSteered.firstIndex(where: { $0.id == id }),
              let removed = removeSteered(at: index) else { return nil }

        onDraftChanged?()
        return removed
    }

    /// Moves the currently shown steered draft back into the editor and focuses the field.
    func editShownSteered() {
        guard let item = removeSteered(at: shownSteeredIndex) else { return }

        draft       = item.text
        draftQuote  = item.quote
        attachments = item.attachments
        requestFocus()
        onDraftChanged?()
    }

    /// Discards the steered draft currently shown in the steer strip.
    func dropShownSteered() {
        guard removeSteered(at: shownSteeredIndex) != nil else { return }

        onDraftChanged?()
    }

    /// Selects a valid page index inside the steer strip.
    func selectSteeredPage(_ page: Int) {
        guard waitingSteered.indices.contains(page) else { return }

        shownSteeredIndex = page
    }

    private func removeQueued(at index: Int) -> QueuedDraft? {
        guard queue.indices.contains(index) else { return nil }

        let removed = queue.remove(at: index)
        clampQueuedIndex()
        return removed
    }

    private func removeSteered(at index: Int) -> QueuedDraft? {
        guard waitingSteered.indices.contains(index) else { return nil }

        let removed = waitingSteered.remove(at: index)
        clampSteeredIndex()
        return removed
    }

    /// Stores the message being replied to and requests keyboard focus in the field.
    func beginReply(to quote: MessageQuote) {
        draftQuote = quote
        requestFocus()
    }

    /// Clears the pending reply quote.
    func clearQuote() {
        draftQuote = nil
    }

    /// Increments the focus request counter so the hosted field becomes first responder.
    func requestFocus() {
        focusRequest += 1
    }

    /// Appends resolved attachments to the draft.
    func addAttachments(_ newAttachments: [MessageAttachment]) {
        guard !newAttachments.isEmpty else { return }

        attachments.append(contentsOf: newAttachments)
        attachmentNotice = nil
    }

    /// Removes one attachment from the draft.
    func removeAttachment(_ attachment: MessageAttachment) {
        attachments.removeAll { $0.id == attachment.id }
    }

    /// Clears the visible attachment warning notice.
    func dismissAttachmentNotice() {
        attachmentNotice = nil
    }

    private func clampQueuedIndex() {
        if queue.isEmpty {
            shownQueuedIndex = 0
        } else if shownQueuedIndex >= queue.count {
            shownQueuedIndex = queue.count - 1
        }
    }

    private func clampSteeredIndex() {
        if waitingSteered.isEmpty {
            shownSteeredIndex = 0
        } else if shownSteeredIndex >= waitingSteered.count {
            shownSteeredIndex = waitingSteered.count - 1
        }
    }
}
