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

    var draft                : String = "" {
        didSet {
            settleOffer()
            commandMenu.follow(draft)
        }
    }
    /// The commands of the agent, while the draft looks for one.
    let commandMenu          = ComposerCommandMenu()
    /// The draft as the person writes it in the field: a change made here is told, and so saved.
    var typedDraft           : String {
        get { draft }
        set {
            guard newValue != draft else { return }

            draft = newValue
            onDraftChanged?()
        }
    }
    /// What the next message quotes, in the order it was quoted.
    var draftQuotes          : [MessageQuote] = [] {
        didSet {
            guard draftQuotes != oldValue else { return }

            settleOffer()
            onQuotesChanged?(draftQuotes)
        }
    }
    /// Called with what the draft quotes whenever that changes, so the chat does not offer it twice.
    @ObservationIgnored
    var onQuotesChanged      : (([MessageQuote]) -> Void)?
    /// Puts a piece where the person is writing, or at a point of the field, when there is a field.
    @ObservationIgnored
    var insertPiece          : ((MessageQuote, CGPoint?) -> Bool)?
    /// The pieces of the chat among the draft's words, one for each of its marks (`PromptPieces`).
    var pieces               : [MessageQuote] {
        get { draftQuotes.filter(\.isBlock) }
        set { draftQuotes = draftQuotes.filter { !$0.isBlock } + newValue }
    }
    var attachments          : [MessageAttachment] = [] {
        didSet {
            settleOffer()
            onAttachmentsChanged?()
        }
    }
    /// What the last turn left broken, proposed for the next message until something else is written.
    private(set) var offeredFailure: MessageQuote?
    /// The ones that were turned down, or taken once: nothing is proposed twice.
    @ObservationIgnored
    private var settledFailures: [MessageQuote] = []
    var attachmentNotice     : String?
    #if os(macOS)
    let previews = AttachmentPreviews()
    #endif
    var queue                : [QueuedDraft] = []
    var waitingSteered       : [QueuedDraft] = []
    var canAnswer            : Bool = true
    var isAnswering          : Bool = false
    /// The agent of this chat waits for a yes or a no.
    var isAwaitingPermission : Bool = false
    /// Tools started so far in the chats shown here.
    private(set) var toolsStarted : Int = 0
    /// The last steered message that joined the conversation, rather than being removed or edited.
    private(set) var acceptedSteer: ComposerSteerIntake?
    var focusRequest         : Int = 0
    var height               : CGFloat = 104
    var isFileImporterVisible: Bool = false
    var modelSelection       : ModelSelection {
        didSet { showCommands() }
    }
    /// What the agent of the chat's session offers, which another one would not know.
    private var agentCommands: (provider: ModelProvider, commands: [AgentCommand])?
    var offeredProviders     : [ModelProvider]
    var catalogues           : [ModelProvider: [ModelInfo]] {
        didSet { preselectModel() }
    }
    /// The model each agent begins with, of those that say.
    @ObservationIgnored
    private var startingModels: [ModelProvider: String] = [:]
    /// The model a new chat was given, and what it had before, until somebody chooses or writes to it.
    @ObservationIgnored
    private var preselection: (given: ModelSelection, before: ModelSelection)?
    /// Whether nothing was said in the chat yet. One that began without a model goes on without.
    @ObservationIgnored
    var isNewChat: () -> Bool = { true }
    /// The agents that told their own models in this launch. Of the others there is only what CoCo knows beforehand.
    private(set) var listedProviders: Set<ModelProvider> = []
    /// Those among them that told of no model.
    private var silentProviders: Set<ModelProvider> = []
    var liveOptionsByProvider: [ModelProvider: ProviderSessionOptions] = [:]
    var activeSessionSelection: ModelSelection?
    /// What each agent can be told to ask for: what its session said, or else what is known of it beforehand.
    var permissionModesByProvider: [ModelProvider: PermissionModes] = [:]
    var waitingProviders     : Set<ModelProvider> = []
    var catalogueErrorByProvider: [ModelProvider: String] = [:]
    var modelButtonFrame     : CGRect = .zero
    var projectButtonFrame   : CGRect = .zero
    var permissionButtonFrame: CGRect = .zero
    /// Of the rows above the field.
    var shelfFrame           : CGRect = .zero

    /// The browser a control of the composer opened, one at a time.
    private var browser: ComposerPanel.ID?

    var isBrowsingModels: Bool {
        get { browser == .models }
        set { browse(.models, newValue) }
    }

    var isBrowsingProjects: Bool {
        get { browser == .projects }
        set { browse(.projects, newValue) }
    }

    var isBrowsingPermissions: Bool {
        get { browser == .permissions }
        set { browse(.permissions, newValue) }
    }

    /// Closing one that is not open leaves the one that is.
    private func browse(_ panel: ComposerPanel.ID, _ isOpen: Bool) {
        if isOpen {
            browser = panel
        } else if browser == panel {
            browser = nil
        }
    }

    /// The browser open above the composer. Setting nil closes whichever it is.
    var openPanel: ComposerPanel.ID? {
        get {
            browser ?? (commandMenu.isOpen ? .commands : nil)
        }
        set {
            browser = newValue == .commands ? nil : newValue
            if newValue != .commands { commandMenu.close() }
        }
    }

    /// Called when pending queues or editable drafts are mutated by typing or user/dispatch actions.
    /// Never called during `applyDraft(_:)` restoration.
    var onDraftChanged: (() -> Void)?

    /// Called whenever the draft shows other files, a restored draft's included.
    var onAttachmentsChanged: (() -> Void)?

    /// Called when the picker shows an agent that has yet to be asked for its models.
    @ObservationIgnored
    var onModelsWanted: ((ModelProvider) -> Void)?

    /// Called with files that left the composer without being sent.
    var onDiscard: (([MessageAttachment]) -> Void)?

    /// Files being read for this draft whose cards are not here yet. It does not leave without them.
    var filesOnTheirWay = 0

    /// What was selected before a waiting message was taken back with the model it was written for.
    @ObservationIgnored
    private var selectionBeforeEdit: ModelSelection?

    var isTakingInFiles: Bool {
        filesOnTheirWay > 0
    }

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
            errors         : catalogueErrorByProvider,
            silent         : silentProviders
        )
    }

    /// The name `selection`'s model goes by here.
    func title(of selection: ModelSelection) -> String {
        effectiveCatalogues[selection.provider]?.first { $0.id == selection.model }?.shortTitle
            ?? ModelInfo.displayName(for: selection.model)
    }

    private var effectiveCatalogues: [ModelProvider: [ModelInfo]] {
        // What was listed last is in `catalogues`, by a session or for the picker.
        var resolved = catalogues
        for (provider, options) in liveOptionsByProvider where options.advertisesDynamicOptions && options.availableModels.isEmpty {
            // Agent advertises dynamic options with no listed models: do not invent IDs.
            resolved[provider] = []
        }
        return resolved
    }

    func applyLiveSessionOptions(
        _ options   : ProviderSessionOptions,
        for provider: ModelProvider
    ) {
        liveOptionsByProvider[provider] = options
        permissionModesByProvider[provider] = options.permissionModes
        waitingProviders.remove(provider)
        // Nobody chose one in its session yet, so it is the agent's own.
        if isNewChat(), let modelID = options.modelID { startingModels[provider] = modelID }
        if !options.availableModels.isEmpty {
            catalogues[provider] = options.availableModels
            listedProviders.insert(provider)
            silentProviders.remove(provider)
        }
        catalogueErrorByProvider.removeValue(forKey: provider)
    }

    /// Has the agent asked for its models, once in a launch unless it is to be asked `again`. An API profile has those
    /// its server listed when it was last tested.
    func wantModels(
        of provider: ModelProvider,
        again      : Bool = false
    ) {
        guard let onModelsWanted, offeredProviders.contains(provider), APIProfileKind(provider: provider) == nil,
              again || !listedProviders.contains(provider),
              waitingProviders.insert(provider).inserted else { return }

        catalogueErrorByProvider.removeValue(forKey: provider)
        silentProviders.remove(provider)
        onModelsWanted(provider)
    }

    /// The models `provider` listed, outside of any chat, and the one it begins with. One that has none to choose from is
    /// not asked at each look, and the picker says so.
    func showModels(
        _ models   : [ModelInfo],
        of provider: ModelProvider,
        current    : String? = nil
    ) {
        waitingProviders.remove(provider)
        listedProviders.insert(provider)
        guard !models.isEmpty else {
            silentProviders.insert(provider)
            return
        }
        silentProviders.remove(provider)
        // These are newer than what a session said when it knew of none.
        if liveOptionsByProvider[provider]?.availableModels.isEmpty == true { liveOptionsByProvider[provider] = nil }
        if let current { startingModels[provider] = current }
        catalogues[provider] = models
    }

    /// Gives a new chat nobody chose a model for the one its agent begins with, or else the first it told. Nobody wrote
    /// anything, so the draft is not told to have changed.
    private func preselectModel() {
        let before = preselection.flatMap { $0.given == modelSelection ? $0.before : nil } ?? modelSelection
        guard before.model.isEmpty, isNewChat(),
              let given = ComposerModelChoice.preselection(
                  for     : before,
                  among   : effectiveCatalogues[before.provider] ?? [],
                  reported: startingModels[before.provider]
              ) else { return }

        preselection = (given, before)
        if modelSelection != given { modelSelection = given }
    }

    /// The next look at `provider` asks again.
    func noteUnlisted(
        _ provider   : ModelProvider,
        because error: ProviderError
    ) {
        waitingProviders.remove(provider)
        catalogueErrorByProvider[provider] = "Could not load the models. \(error.localizedDescription)"
    }

    func invalidateLiveOptions(for provider: ModelProvider) {
        liveOptionsByProvider.removeValue(forKey: provider)
        listedProviders.remove(provider)
        silentProviders.remove(provider)
        permissionModesByProvider.removeValue(forKey: provider)
        catalogueErrorByProvider.removeValue(forKey: provider)
        if activeSessionSelection?.provider == provider {
            activeSessionSelection = nil
        }
    }

    /// Lets the person find `commands` after a slash, for as long as `provider` is the one that is asked.
    func offerCommands(
        _ commands : [AgentCommand],
        of provider: ModelProvider
    ) {
        agentCommands = (provider, commands)
        showCommands()
    }

    private func showCommands() {
        commandMenu.offer(agentCommands?.provider == modelSelection.provider ? agentCommands?.commands ?? [] : [])
    }

    /// Updates the selected provider, model, and effort and closes the model popover, unless there is more to choose in it.
    func selectModel(
        _ next: ModelSelection,
        closes: Bool = true
    ) {
        modelSelection      = next
        selectionBeforeEdit = nil
        preselection        = nil
        catalogueErrorByProvider.removeValue(forKey: next.provider)
        preselectModel()
        if closes { isBrowsingModels = false }
    }

    /// Nil when there is nothing to choose. An earlier choice can always be taken back.
    var permissionModes: PermissionModes? {
        permissionModesByProvider[modelSelection.provider] ?? (modelSelection.permissionMode == nil ? nil : PermissionModes.none)
    }

    /// Applies from the next message on.
    func selectPermissionMode(_ id: String) {
        var next = modelSelection
        next.permissionMode = id == permissionModes?.resting ? nil : id
        selectModel(next)
        isBrowsingPermissions = false
    }

    /// Captures the editable draft fields and pending queues for per-thread isolation without mutating the composer.
    func captureDraft() -> ThreadDraft {
        ThreadDraft(
            text          : draft,
            quotes        : draftQuotes,
            attachments   : attachments,
            modelSelection: modelSelection,
            queue         : queue.isEmpty ? nil : queue,
            waitingSteered: waitingSteered.isEmpty ? nil : waitingSteered
        )
    }

    /// Restores a thread's saved draft and pending queues, resetting live model state and page indices.
    func applyDraft(_ saved: ThreadDraft) {
        // It is about the chat that is left, which proposes it again when it is back.
        offeredFailure     = nil
        draft              = saved.text
        draftQuotes        = saved.quotes
        attachments        = saved.attachments
        modelSelection     = saved.modelSelection ?? defaultModelSelection
        selectionBeforeEdit = nil
        preselection       = nil
        queue              = saved.queue ?? []
        waitingSteered     = saved.waitingSteered ?? []
        liveOptionsByProvider.removeAll()
        permissionModesByProvider.removeAll()
        waitingProviders.removeAll()
        catalogueErrorByProvider.removeAll()
        activeSessionSelection = nil
        preselectModel()
        agentCommands      = nil
        showCommands()
        // Nobody is typing it now.
        commandMenu.close()
        attachmentNotice = nil
        browser          = nil
    }

    nonisolated static let defaultCatalogues: [ModelProvider: [ModelInfo]] = [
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
        .openAIAPI: [
            ModelInfo(
                id           : "gpt-5.4",
                title        : "GPT-5.4 (API)",
                efforts      : ReasoningEffort.presets,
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
        hasText || !attachments.isEmpty || draftQuotes.hasNotes
    }

    var canSend: Bool {
        canAnswer && !isAnswering && hasContent && !isTakingInFiles
    }

    var canQueue: Bool {
        canAnswer && isAnswering && hasContent && !isTakingInFiles
    }

    var canSteer: Bool {
        canQueue && attachments.isEmpty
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
        guard hasContent, !isTakingInFiles else { return nil }

        let taken = QueuedDraft(
            text          : PromptPieces.written(draft, with: pieces).trimmingCharacters(in: .whitespacesAndNewlines),
            attachments   : attachments,
            quotes        : draftQuotes.filter { !$0.isBlock },
            modelSelection: modelSelection
        )
        draft              = ""
        draftQuotes        = []
        attachments        = []
        isBrowsingProjects = false
        modelSelection      = selectionBeforeEdit ?? modelSelection
        selectionBeforeEdit = nil
        preselection        = nil
        return taken
    }

    /// Everything waiting to leave, in the order it will: steered messages first.
    var outgoing: [OutgoingMessage] {
        waitingSteered.map { OutgoingMessage($0, isSteered: true) }
            + queue.map { OutgoingMessage($0, isSteered: false) }
    }

    /// Appends the current draft to the pending queue and clears the editing fields.
    @discardableResult
    func enqueueCurrentDraft() -> QueuedDraft? {
        guard let queued = consumeEditableDraft() else { return nil }

        queue.append(queued)
        onDraftChanged?()
        return queued
    }

    /// Puts a message that was not written here at the end of the queue.
    func enqueue(_ message: QueuedDraft) {
        queue.append(message)
        onDraftChanged?()
    }

    /// Removes and returns the oldest queued draft for automatic dispatch after a turn ends.
    func takeFirstQueued() -> QueuedDraft? {
        queue.first.flatMap { removeQueued(id: $0.id) }
    }

    /// Removes and returns the queued draft matching `id`, if still present.
    @discardableResult
    func removeQueued(id: UUID) -> QueuedDraft? {
        guard let index = queue.firstIndex(where: { $0.id == id }) else { return nil }

        let removed = queue.remove(at: index)
        onDraftChanged?()
        return removed
    }

    /// Moves a queued draft to another place in the queue. Steered ones always go first.
    func moveQueued(
        id      : UUID,
        to index: Int
    ) {
        guard queue.indices.contains(index),
              let current = queue.firstIndex(where: { $0.id == id }), current != index else { return }

        queue.insert(queue.remove(at: current), at: index)
        onDraftChanged?()
    }

    /// Moves a waiting message back into the editor and focuses the field. What was being written is not
    /// lost: it waits in its place. Files still being read belong to it, so nothing moves until they are here.
    func editOutgoing(id: UUID) {
        guard !isTakingInFiles else { return }

        let place = queue.firstIndex { $0.id == id } ?? 0
        guard let item = withdraw(id) else { return }

        if let current = consumeEditableDraft() {
            queue.insert(current, at: place)
        }
        load(item)
        requestFocus()
        onDraftChanged?()
    }

    /// Takes back a message that did not leave: into the editor when `isEditable` and nothing is being written
    /// there, or else ahead of those that wait.
    func giveBack(
        _ message : QueuedDraft,
        isSteered : Bool,
        isEditable: Bool
    ) {
        if isEditable, !hasContent, draftQuotes.isEmpty, !isTakingInFiles {
            load(message)
        } else if isSteered {
            waitingSteered.insert(message, at: 0)
        } else {
            queue.insert(message, at: 0)
        }
        onDraftChanged?()
    }

    /// Puts a message in the editor, for the model it was written for.
    private func load(_ message: QueuedDraft) {
        draft       = message.text
        draftQuotes = message.quotes
        attachments = message.attachments
        if let selection = message.modelSelection, selection != modelSelection {
            selectionBeforeEdit = selectionBeforeEdit ?? modelSelection
            modelSelection      = selection
        }
    }

    /// Discards a waiting message.
    func dropOutgoing(id: UUID) {
        guard let dropped = withdraw(id) else { return }

        onDiscard?(dropped.attachments)
        onDraftChanged?()
    }

    private func withdraw(_ id: UUID) -> QueuedDraft? {
        if let index = queue.firstIndex(where: { $0.id == id }) {
            return queue.remove(at: index)
        }
        return waitingSteered.firstIndex { $0.id == id }.map { waitingSteered.remove(at: $0) }
    }

    /// Moves the current text-only draft into the steering strip so it runs ahead of queued drafts.
    @discardableResult
    func steerCurrentDraft() -> QueuedDraft? {
        guard canSteer, let steered = consumeEditableDraft() else { return nil }

        waitingSteered.append(steered)
        onDraftChanged?()
        return steered
    }

    /// Removes and returns the oldest steered draft waiting to join next.
    func takeFirstSteered() -> QueuedDraft? {
        waitingSteered.first.flatMap { takeSteered(id: $0.id) }
    }

    /// Removes and returns the steered draft matching `id` as it joins the conversation.
    @discardableResult
    func takeSteered(id: UUID) -> QueuedDraft? {
        guard let index = waitingSteered.firstIndex(where: { $0.id == id }) else { return nil }

        let taken     = waitingSteered.remove(at: index)
        acceptedSteer = ComposerSteerIntake(message: OutgoingMessage(taken, isSteered: true), row: index)
        onDraftChanged?()
        return taken
    }

    /// The agent began using a tool.
    func noteToolStarted() {
        toolsStarted += 1
    }

    /// Quotes a message, unless the draft already quotes the same words of it, and goes back to the field.
    func beginReply(to quote: MessageQuote) {
        if !draftQuotes.contains(where: quote.isSame) {
            saveQuote(quote)
        }
        requestFocus()
    }

    /// Puts a piece of the chat in the draft: a failure among its quotes, anything else among its words, at
    /// `point` or where the person is writing. False when it is there already: nothing is there twice.
    func take(_ piece: MessageQuote, at point: CGPoint? = nil) -> Bool {
        guard !draftQuotes.contains(where: piece.isSame) else { return false }

        if !piece.isBlock {
            saveQuote(piece)
        } else if insertPiece?(piece, point) != true {
            draftQuotes.append(piece)
            draft.append(PromptPieces.mark)
        }
        requestFocus()
        onDraftChanged?()
        return true
    }

    #if os(macOS)
    /// Puts notes about the changes at the end of the draft: the lines each is about as a piece, and under it what
    /// was written, to be read again and changed like any other words.
    func take(_ notes: [DiffNote]) {
        var words = draft
        for note in notes where !note.isBlank {
            if !words.isEmpty { words += words.hasSuffix("\n") ? "\n" : "\n\n" }
            words += "\(PromptPieces.mark)\(note.place)\n\(note.trimmedText)"
            draftQuotes.append(note.piece)
        }
        guard words != draft else { return }

        draft = words + "\n"
        requestFocus()
        onDraftChanged?()
    }
    #endif

    /// Proposes `failure`, or takes back what was proposed when there is none.
    func offer(_ failure: MessageQuote?) {
        guard let failure, !settledFailures.contains(where: failure.isSame) else {
            if offeredFailure != nil { offeredFailure = nil }
            return
        }
        // The same one keeps its row.
        guard offeredFailure?.isSame(as: failure) != true else { return }

        offeredFailure = failure
        settleOffer()
    }

    /// Puts the failure proposed in the draft, where its row stays.
    func takeOffer() {
        guard let failure = offeredFailure else { return }

        declineOffer()
        _ = take(failure)
    }

    func declineOffer() {
        guard let failure = offeredFailure else { return }

        settledFailures.append(failure)
        offeredFailure = nil
    }

    /// The person is already at something else.
    private func settleOffer() {
        guard offeredFailure != nil, !(draft.isEmpty && draftQuotes.isEmpty && attachments.isEmpty && outgoing.isEmpty)
        else { return }

        declineOffer()
    }

    /// Adds `quote` to the draft, or puts it in the place of the one it is a new version of.
    func saveQuote(_ quote: MessageQuote) {
        if let index = draftQuotes.firstIndex(where: { $0.id == quote.id }) {
            draftQuotes[index] = quote
        } else {
            draftQuotes.append(quote)
        }
        onDraftChanged?()
    }

    func removeQuote(id: UUID) {
        guard draftQuotes.contains(where: { $0.id == id }) else { return }

        draftQuotes.removeAll { $0.id == id }
        onDraftChanged?()
    }

    /// Takes the comments on code out of the draft, to go in a message of their own. What is being written stays.
    func takeComments() -> [MessageQuote] {
        let taken = draftQuotes.filter { $0.anchor != nil && $0.note != nil }
        guard !taken.isEmpty else { return [] }

        draftQuotes.removeAll(where: taken.contains)
        onDraftChanged?()
        return taken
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
        onDraftChanged?()
    }

    /// Removes one attachment from the draft.
    func removeAttachment(_ attachment: MessageAttachment) {
        attachments.removeAll { $0.id == attachment.id }
        onDiscard?([attachment])
        onDraftChanged?()
    }

    /// Clears the visible attachment warning notice.
    func dismissAttachmentNotice() {
        attachmentNotice = nil
    }
}
