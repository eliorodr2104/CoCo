#if os(macOS)
import AppKit
import Foundation
import Observation

/// ConversationViewModel coordinates one conversation's transcript controller, composer state, and
/// asynchronous send/stop/load tasks.
///
/// Dependencies are injected through protocols from the composition root. Tasks launched by this
/// model are stored and cancelled when replaced or when the owner deinitializes.
@Observable
@MainActor
final class ConversationViewModel {

    typealias ConversationStore = ConversationWindowSource & ConversationWriting

    private(set) var conversationID: UUID

    /// What the agent session of each chat has used so far.
    var sessionUsage: [UUID: SessionUsage] = [:]

    let assistantName : String
    let transcript    : TranscriptController
    let composer      : ComposerViewModel

    /// Called once when the first message is sent in an empty chat so the shell can file the thread.
    var onFirstMessage: ((_ conversationID: UUID, _ firstText: String) -> Void)?

    /// Whether nothing was said in a chat yet. Whoever files the chats knows, also before the transcript is read.
    @ObservationIgnored
    var isNewChat: ((UUID) -> Bool)?

    /// Called when a live response finishes so the sidebar can update the thread's status.
    var onTurnFinished: ((_ conversationID: UUID) -> Void)?

    /// Called with a chat copied from another up to one of its messages, ready to be filed and opened.
    var onForked: ((_ origin: UUID, _ copy: UUID) -> Void)?

    /// Called when a response came whole, and not when it was stopped.
    var onAnswered: ((_ conversationID: UUID) -> Void)?

    /// Called when a live response fails, with why, so the sidebar can mark the thread as errored.
    var onTurnFailed: ((TurnFailure) -> Void)?

    /// Called when a live response starts running so the sidebar can show the working status.
    var onTurnStarted: ((_ conversationID: UUID, _ provider: ModelProvider) -> Void)?

    /// Called once for every turn that reached its agent, however it ended.
    var onTurnMeasured: ((ConversationTurn, TurnMeasure) -> Void)?

    /// Called when an agent says, at any time, how much of its plan is used.
    var onLimitsUpdated: ((_ provider: ModelProvider, _ limits: ProviderLimits) -> Void)?

    /// Called when an agent begins or ceases to wait for the person, for an approval or for the answer to a question.
    var onAwaitingChange: ((_ conversationID: UUID, _ isAwaiting: Bool) -> Void)?

    /// Supplies the working directory (`cwd`) passed into ACP `session/new`.
    var workingDirectoryProvider: ((_ conversationID: UUID) -> URL?)?

    /// Supplies the owning project ID so per-project MCP overrides apply accurately.
    var projectIDProvider: ((_ conversationID: UUID) -> UUID?)?

    /// Optional hook to run a recovery command inside an embedded terminal; defaults to copying it.
    var onRunTerminalCommand: ((TerminalCommandSuggestion) -> Void)?

    /// Called whenever per-thread composer drafts change, at each key pressed too: `snapshotDrafts()` has them.
    var onDraftsChanged: (() -> Void)?

    /// Called whenever a provider-scoped remote session binding is recorded or updated.
    var onSessionBindingsChanged: (() -> Void)?

    /// Whether pasted files no chat mentions are deleted. Not while an older history that may need them waits to be
    /// recovered.
    var prunesAttachments = true

    /// The approval the chat on screen waits for, when any.
    var pendingPermission: ProviderPermissionRequest? {
        awaitingPermission[conversationID]
    }

    /// Threads that still hold a turn or a stop in progress.
    var runningConversationIDs: Set<UUID> {
        Set(runs.keys)
    }

    /// Whether `id` is being answered, on screen or not.
    func isAnswering(in id: UUID) -> Bool {
        runs[id].map { $0.turn != nil || $0.replacement != nil } ?? false
    }

    /// Carries each sent message from the composer to its bubble in the transcript.
    let flight = SentBubbleFlight()

    /// Where the person writes about a passage they quote.
    let quoteCard = QuoteCardModel()

    /// Carries pieces of the chat into the composer.
    let pieces = PieceFlight()

    /// What the person says of the files' lines, with what is answered.
    let comments = CodeComments()

    /// They are about to be looked for in the messages that are not sent.
    @ObservationIgnored
    var isFollowingComments = false

    /// The field the message is written in, the same one wherever the window shows the chat.
    let field = ComposerField.Link()

    var preferences: ConversationPreferences

    private let source          : any ConversationStore
    private let workspace       : any WorkspaceOpening
    private let acpRegistry     : ProviderRegistry
    private let permissionBridge: ProviderPermissionBridge
    private let permissionPolicy: ProviderPermissionPolicy
    private let attachmentStore : AttachmentStore

    private struct LiveSessionRecord: Sendable {
        let provider            : ModelProvider
        let sessionID           : String
        let connectionGeneration: UUID
        let cwd                 : String
        let profilePath         : String?
        let profileID           : UUID?

        var adapterKey: SessionAdapterKey {
            SessionAdapterKey(
                provider            : provider,
                sessionID           : sessionID,
                connectionGeneration: connectionGeneration
            )
        }
    }

    /// What one thread is doing. It lives on whether or not the thread is on screen.
    private struct ThreadRun {
        var turn       : ConversationTurn?
        var client     : (any ProviderClientProtocol)?
        var replyTask  : Task<Void, Never>?
        var stopTask   : Task<Void, Never>?
        /// The "send now" waiting for the turn it interrupted to end.
        var replacement: UUID?
        /// The message of `turn` until the chat holds it, when nothing else does.
        var unsent     : (message: QueuedDraft, isSteered: Bool)?

        var isIdle: Bool {
            turn == nil && replyTask == nil && stopTask == nil && replacement == nil
        }
    }

    /// How long the agent of a stopped turn has to end it, before the chat goes on without it.
    @ObservationIgnored
    var turnEndLimit: Duration = .seconds(10)

    /// How long nothing is typed before the session of a new chat is opened, ahead of its first message. Nil, as in tests
    /// and previews, waits for the message: opening it starts the agent.
    @ObservationIgnored
    var preopenDelay: Duration?

    /// A session being opened ahead of the first message of its chat.
    private struct Preopening {
        let id        = UUID()
        let provider  : ModelProvider
        let task      : Task<Void, Never>
        /// The folder it is opened in, once it is: from then on the message waits for it, and does not open another.
        var cwd       : String?
    }

    private typealias Cancellation = (client: any ProviderClientProtocol, sessionID: String)

    private var hasSeededSample          = false
    private var loadTask                 : Task<Void, Never>?
    private var runs                     : [UUID: ThreadRun] = [:]
    private var activeClientByProvider   : [ModelProvider: (client: any ProviderClientProtocol, generation: UUID)] = [:]
    private var sessionsByConversation   : [UUID: LiveSessionRecord] = [:]
    private var sessionBindingCandidates : [SessionBindingKey: PersistedConversationSnapshot.SessionBinding] = [:]
    private var draftsByConversation     : [UUID: ThreadDraft] = [:]
    private var adaptersByKey            : [SessionAdapterKey: ProviderTurnAdapter] = [:]
    private var providerListeners        : [ModelProvider: (generation: UUID, task: Task<Void, Never>)] = [:]
    private var interactionsByID         : [UUID: AgentInteraction] = [:]
    private var interactionConversation  : [UUID: UUID] = [:]
    private var requestsByInteraction    : [UUID: ProviderPermissionRequest] = [:]
    /// The agent each chat was last with, for as long as this launch knows.
    private var lastProvider             : [UUID: ModelProvider] = [:]
    /// Chats whose agent has yet to be told what was said before it came: in a fork, after another agent, after a
    /// relaunch.
    private var awaitingHistory          : Set<UUID> = []
    private var awaitingPermission       : [UUID: ProviderPermissionRequest] = [:]
    /// Files on their way to a draft, by import. One whose chat was deleted meanwhile is no longer here.
    private var importsByID              : [UUID: (conversationID: UUID, count: Int)] = [:]
    /// The chat of each question an agent waits for.
    private var openQuestions            : [UUID: UUID] = [:]
    /// Steered messages an agent is being asked to take, and whether to ask once more should it refuse.
    private var offers                   : [UUID: Bool] = [:]
    private var commandsBySession        : [SessionAdapterKey: [AgentCommand]] = [:]
    private var preopenings              : [UUID: Preopening] = [:]
    /// Agents that could not be opened ahead. The next message tells why, and until one gets through they are left alone.
    private var unopenedProviders        : Set<ModelProvider> = []

    init(
        conversationID  : UUID,
        assistantName   : String = "CoCo",
        source          : any ConversationStore,
        workspace       : any WorkspaceOpening,
        acpRegistry     : ProviderRegistry? = nil,
        permissionBridge: ProviderPermissionBridge? = nil,
        permissionPolicy: ProviderPermissionPolicy = ProviderPermissionPolicy(),
        attachmentStore : AttachmentStore = AttachmentStore(
            folder: FileManager.default.temporaryDirectory.appending(path: "CoCo-Attachments")
        ),
        preferences     : ConversationPreferences = ConversationPreferences()
    ) {
        let resolvedBridge = permissionBridge ?? ProviderPermissionBridge()
        let resolvedRegistry = acpRegistry ?? ProviderRegistry(permissionHandler: resolvedBridge)

        self.conversationID   = conversationID
        self.assistantName    = assistantName
        self.source           = source
        self.workspace        = workspace
        self.acpRegistry      = resolvedRegistry
        self.permissionBridge = resolvedBridge
        self.permissionPolicy = permissionPolicy
        self.attachmentStore  = attachmentStore
        self.preferences      = preferences
        self.composer         = ComposerViewModel(recipient: assistantName)
        self.transcript       = TranscriptController(
            source   : source,
            workspace: workspace
        )

        composer.onDraftChanged = { [weak self] in
            self?.preopenSoon()
            self?.followComments()
            self?.onDraftsChanged?()
        }
        composer.onAttachmentsChanged = { [weak self] in
            self?.readMissingPreviews()
        }
        composer.isNewChat = { [weak self] in
            guard let self, self.runs[self.conversationID] == nil else { return false }

            return self.isNewChat?(self.conversationID) ?? self.transcript.isEmpty
        }
        composer.onModelsWanted = { [weak self] provider in
            self?.listModels(of: provider)
        }
        composer.onDiscard = { [weak self] attachments in
            self?.forget(attachments)
        }

        transcript.onInteractionAction = { [weak self] action in
            self?.handleInteractionAction(action)
        }
        transcript.onRunTerminalCommand = { [weak self] suggestion in
            // The chat left stays on screen until the next one is read, and its command is not for the next one's folder.
            guard let self, self.transcript.shownConversationID == self.conversationID else { return }

            if let handler = self.onRunTerminalCommand {
                handler(suggestion)
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(suggestion.command, forType: .string)
            }
        }

        transcript.workingDirectory = { [weak self] in
            guard let self else { return nil }

            return self.workingDirectoryProvider?(self.conversationID)
        }
        transcript.onReply = { [weak self] quote in
            self?.composer.beginReply(to: quote)
        }
        transcript.onReplay = { [weak self] messageID in
            self?.replay(messageID)
        }
        transcript.onFork = { [weak self] messageID in
            self?.fork(from: messageID)
        }
        transcript.pieceFlight = pieces
        pieces.onTake = { [weak self] piece, point in
            self?.composer.take(piece, at: point) ?? false
        }
        pieces.onTakeNotes = { [weak self] notes in
            self?.composer.take(notes)
        }
        transcript.onOpenFailure = { [weak self] failure in
            self?.composer.offer(failure)
        }
        composer.onQuotesChanged = { [weak self] quotes in
            self?.transcript.heldPieces = quotes
        }
        transcript.onQuote = { [weak self] quote, origin in
            guard let self else { return }

            self.quoteCard.open(quote, from: origin, in: self.composer) { [weak self] in
                self?.transcript.quoteOrigin(of: quote.messageID)
            }
        }
        quoteCard.onEnd = { [weak self] isSaved in
            self?.transcript.returnSelection(isQuoted: isSaved)
        }
        transcript.onOpenAttachment = { [weak self] tile in
            self?.workspace.open(tile.url)
        }
        transcript.onHeldBubble = { [weak self] messageID, frame, image in
            self?.flight.aim(
                at       : frame,
                image    : image,
                messageID: messageID
            )
        }
        flight.onLanded = { [weak self] messageID in
            self?.transcript.releaseHeld(messageID)
        }
        flight.onAbandoned = { [weak self] in
            self?.transcript.cancelHold()
        }
        // A reader further up stays there, told by the transcript's pill that the message went.
        flight.canLift = { [weak self] in
            self?.transcript.isAtBottom ?? false
        }
        wireComments()
    }

    isolated deinit {
        loadTask?.cancel()
        stopPreopening()
        for run in runs.values {
            run.replyTask?.cancel()
            run.stopTask?.cancel()
            if let client = run.client, let sessionID = run.turn?.sessionID {
                Task {
                    try? await client.cancel(sessionID: sessionID)
                }
            }
        }
        for listener in providerListeners.values {
            listener.task.cancel()
        }
        // Only its own: the bridge is shared.
        for questionID in openQuestions.keys {
            permissionBridge.settle(questionID, with: .cancelled)
        }
        for request in requestsByInteraction.values {
            permissionBridge.respond(to: request, optionID: nil)
        }
    }

    /// Makes this the model that shows what agents ask, for permission or to know. The bridge has one, chosen once
    /// by whoever builds the services: a model that comes later must not take the requests from it.
    func takePermissionRequests() {
        permissionBridge.onRequest = { [weak self] request in
            self?.handlePermissionRequest(request)
        }
        permissionBridge.onSettled = { [weak self] request, optionID in
            self?.handlePermissionSettled(request, optionID: optionID)
        }
        permissionBridge.onQuestion = { [weak self] question, sessionID, provider in
            guard let self else { return }

            askQuestion(question, in: sessionID, of: provider)
        }
        permissionBridge.onQuestionSettled = { [weak self] questionID, resolution in
            self?.handleQuestionSettled(questionID, resolution: resolution)
        }
    }

    func respondToPermission(optionID: String?) {
        guard let pending = pendingPermission else { return }

        if let interactionID = requestsByInteraction.first(where: { $0.value == pending })?.key {
            resolvePermissionInteraction(
                interactionID: interactionID,
                optionID     : optionID
            )
            return
        }
        permissionBridge.respond(to: pending, optionID: optionID)
    }

    /// Populates the initial sample conversation if empty and opens it in the transcript.
    func loadSampleConversation() {
        guard !hasSeededSample else { return }
        hasSeededSample = true

        loadTask?.cancel()
        let sampleID = conversationID
        loadTask = Task { [weak self] in
            guard let self else { return }

            let now         = Date()
            let assistantID = UUID()

            _ = await source.appendMessage(
                in       : sampleID,
                authorID : nil,
                text     : "Can you clean up the API badge styling and verify the build?",
                createdAt: now.addingTimeInterval(-240)
            )
            guard !Task.isCancelled else { return }

            _ = await source.appendEvent(
                in       : sampleID,
                authorID : assistantID,
                type     : .executionStarted,
                timestamp: now.addingTimeInterval(-232)
            )
            guard !Task.isCancelled else { return }

            _ = await source.appendEvent(
                in       : sampleID,
                authorID : assistantID,
                type     : .toolCompleted,
                summary  : "Thought: Initial thought assumed a styled badge background works best, but user feedback demands a minimal shadow-only label.",
                timestamp: now.addingTimeInterval(-229)
            )
            guard !Task.isCancelled else { return }

            _ = await source.appendEvent(
                in       : sampleID,
                authorID : assistantID,
                type     : .toolCompleted,
                summary  : "Edited CoCo/Views/Conversation/Composer/ModelPicker/ProviderIcon.swift",
                timestamp: now.addingTimeInterval(-226)
            )
            guard !Task.isCancelled else { return }

            _ = await source.appendEvent(
                in       : sampleID,
                authorID : assistantID,
                type     : .toolCompleted,
                summary  : "Edited CoCo/Models/Conversation/Models/ModelProvider.swift",
                timestamp: now.addingTimeInterval(-223)
            )
            guard !Task.isCancelled else { return }

            _ = await source.appendEvent(
                in       : sampleID,
                authorID : assistantID,
                type     : .toolCompleted,
                summary  : "Ran mkdir -p .build && xcodebuild -project CoCo.xcodeproj -scheme CoCo build",
                timestamp: now.addingTimeInterval(-220)
            )
            guard !Task.isCancelled else { return }

            _ = await source.appendEvent(
                in       : sampleID,
                authorID : assistantID,
                type     : .executionCompleted,
                timestamp: now.addingTimeInterval(-217.5)
            )
            guard !Task.isCancelled else { return }

            _ = await source.appendMessage(
                in       : sampleID,
                authorID : assistantID,
                text     : """
                Done — I removed the capsule background behind the `API` badge and kept a subtle shadow for contrast across dark and light surfaces.

                ### Updated files
                - [ProviderIcon.swift](file:///Users/developer/Projects/CoCo/CoCo/Views/Conversation/Composer/ModelPicker/ProviderIcon.swift) — renders the plain `API` label with dual drop shadow.
                - [ModelProvider.swift](file:///Users/developer/Projects/CoCo/CoCo/Models/Conversation/Models/ModelProvider.swift) — enables the badge on all API-backed providers.
                - [MetalBlurText.metal](file:///Users/developer/Projects/CoCo/CoCo/Components/Metal/MetalBlurText.metal) — reused for the final reply blur-morph sweep.

                ```swift
                TranscriptHost(
                    controller : conversation.transcript,
                    bottomInset: conversation.composer.height,
                    preferences: conversation.preferences
                )
                ```

                Click the header above to expand or collapse tool steps, or click any file link to open it.
                """,
                createdAt: now.addingTimeInterval(-218)
            )
            guard !Task.isCancelled else { return }

            let approvedPermission = AgentInteraction(
                kind: .permission(
                    requestID: -101,
                    toolKind : .execute,
                    toolTitle: "xcodebuild -project CoCo.xcodeproj -scheme CoCo -configuration Debug build",
                    detail   : "Run a local Debug build to verify the updated badge styling.",
                    options  : [
                        ProviderPermissionOption(optionID: "deny", name: "Deny", kind: .rejectOnce),
                        ProviderPermissionOption(optionID: "allow_once", name: "Allow Once", kind: .allowOnce),
                        ProviderPermissionOption(optionID: "allow_always", name: "Allow Always", kind: .allowAlways),
                    ]
                ),
                resolution: .approved(optionID: "allow_once", label: "Allow Once"),
                isCollapsed: false,
                createdAt : now.addingTimeInterval(-222),
                resolvedAt: now.addingTimeInterval(-221)
            )
            interactionsByID[approvedPermission.id] = approvedPermission
            _ = await source.appendInteraction(
                approvedPermission,
                in      : sampleID,
                authorID: assistantID
            )
            guard !Task.isCancelled else { return }

            let sampleQuestion = AgentInteraction(
                kind: .question(
                    prompt                 : "Which follow-up check should I run next?",
                    detail                 : "Select one or more options — once submitted this bubble stays compiled and can be collapsed into a tool row.",
                    options                : [
                        .init(id: "preview", label: "Verify Xcode Previews", detail: "Check dark and light rendering states"),
                        .init(id: "tests", label: "Run ACP unit tests", detail: "Validate permission, steer, and bridge parsing"),
                        .init(id: "skip_all", label: "Nothing for now", detail: "Keep the current state as-is"),
                    ],
                    allowsMultipleSelection: true,
                    allowsOther            : true
                ),
                createdAt: now.addingTimeInterval(-217)
            )
            interactionsByID[sampleQuestion.id] = sampleQuestion
            _ = await source.appendInteraction(
                sampleQuestion,
                in      : sampleID,
                authorID: assistantID
            )
            guard !Task.isCancelled else { return }

            transcript.open(
                sampleID,
                assistantName: assistantName
            )
            await transcript.settle()
        }
    }

    #if DEBUG
    /// Shows a chat already written to the source, whose cards answer as an agent's do.
    func openSample(_ interactions: [AgentInteraction], expanding tools: [UUID]) async {
        hasSeededSample = true
        for interaction in interactions {
            interactionsByID[interaction.id]        = interaction
            interactionConversation[interaction.id] = conversationID
        }
        transcript.open(conversationID, assistantName: assistantName)
        await transcript.settle()
        for tool in tools {
            transcript.toggle(.toolRun(tool))
        }
    }
    #endif

    /// Returns the draft associated with `id`, reading live composer state for the active thread.
    func draft(for id: UUID) -> ThreadDraft? {
        if id == conversationID {
            return composer.captureDraft()
        }
        return draftsByConversation[id]
    }

    /// Exports all per-thread drafts including the active thread's live composer draft.
    func snapshotDrafts() -> [UUID: ThreadDraft] {
        var copy = draftsByConversation
        copy[conversationID] = composer.captureDraft()
        return copy
    }

    /// Returns `true` when `turn` is still the turn its thread is running and the current task has not been
    /// cancelled.
    func owns(_ turn: ConversationTurn) -> Bool {
        runs[turn.conversationID]?.turn?.id == turn.id
            && !Task.isCancelled
    }

    /// Exports durable remote session binding candidates suitable for persistence.
    func snapshotSessionBindings() -> [PersistedConversationSnapshot.SessionBinding] {
        sessionBindingCandidates.values.sorted { lhs, rhs in
            if lhs.conversationID != rhs.conversationID {
                return lhs.conversationID.uuidString < rhs.conversationID.uuidString
            }
            if lhs.provider != rhs.provider {
                return lhs.provider.rawValue < rhs.provider.rawValue
            }
            return lhs.sessionID < rhs.sessionID
        }
    }

    /// Restores provider-scoped remote session bindings as durable candidates only.
    /// Does not promote persisted IDs straight into live `sessionsByConversation`.
    func restoreSessionBindings(_ bindings: [PersistedConversationSnapshot.SessionBinding]) {
        sessionBindingCandidates.removeAll()
        sessionsByConversation.removeAll()
        for binding in bindings {
            let key = SessionBindingKey(binding: binding)
            sessionBindingCandidates[key] = binding
        }
    }

    /// Opens the initially restored conversation without overwriting its saved draft.
    func restoreInitialConversation(
        _ nextID: UUID,
        drafts  : [UUID: ThreadDraft]
    ) {
        loadTask?.cancel()
        hasSeededSample      = true
        draftsByConversation = drafts
        forgetAttachments(notIn: drafts)
        // Before the draft changes under it.
        quoteCard.close()
        conversationID       = nextID
        composer.isAnswering = false
        composer.applyDraft(drafts[nextID] ?? ThreadDraft())
        followComments()
        transcript.open(
            nextID,
            assistantName: assistantName
        )
    }

    /// Switches the active transcript and composer to another conversation ID, isolating drafts and
    /// leaving the turns of the other threads running.
    func openConversation(_ nextID: UUID) {
        guard nextID != conversationID else { return }

        let outgoingID = conversationID
        draftsByConversation[outgoingID] = composer.captureDraft()

        loadTask?.cancel()

        // Before the draft changes under it.
        quoteCard.close()
        conversationID       = nextID
        composer.applyDraft(draftsByConversation[nextID] ?? ThreadDraft())
        composer.isAnswering          = isAnswering(in: nextID)
        composer.isAwaitingPermission = isAwaitingPerson(in: nextID)
        showImports()
        showCommands()
        followComments()
        transcript.open(
            nextID,
            assistantName: assistantName
        )
        composer.requestFocus()
        onDraftsChanged?()
    }

    /// Sends the current draft immediately, or queues it while a response is running.
    func sendOrQueue() {
        if composer.isAnswering {
            _ = composer.enqueueCurrentDraft()
            return
        }

        guard let outgoing = composer.takeDraft() else {
            flight.finish()
            return
        }

        let wasEmpty = transcript.isEmpty

        // The composer lifted the draft out as a bubble; its row waits for it to land.
        if flight.isWaiting {
            transcript.holdNextSent()
        }
        if wasEmpty {
            onFirstMessage?(conversationID, outgoing.text)
        }
        startTurn(for: outgoing, in: conversationID)
    }

    /// Asks again what the person asked in `messageID`, or in the message it answers, as a new message at the end
    /// of the chat. While the agent answers it waits its turn like any other.
    func replay(_ messageID: UUID) {
        let id = conversationID
        Task { [weak self] in
            guard let self, let asked = await self.question(behind: messageID, in: id), self.conversationID == id else { return }

            // The bytes of a pasted image are gone once it was delivered, and kept while it was not.
            let attachments = asked.attachments.filter {
                FileManager.default.fileExists(atPath: self.attachmentStore.url(of: $0).path)
            }
            if attachments.count < asked.attachments.count {
                self.composer.attachmentNotice = "Asked again without the attachments that are no longer there."
            }
            let draft = QueuedDraft(
                text          : asked.text,
                attachments   : attachments,
                quotes        : asked.quotes,
                modelSelection: self.composer.modelSelection
            )
            self.send(draft)
        }
    }

    /// Sends a message that was not written in the composer. While the agent answers it waits its turn.
    func send(_ message: QueuedDraft) {
        guard !composer.isAnswering else { return composer.enqueue(message) }

        // At once: a glide would still be under way as the message comes in, and stop short of it.
        transcript.scrollToBottom()
        startTurn(for: message, in: conversationID)
    }

    /// The person's message `messageID` is, or answers.
    private func question(
        behind messageID: UUID,
        in id           : UUID
    ) async -> MessageSnapshot? {
        guard let message = try? await source.message(messageID) else { return nil }
        guard !message.isFromPerson else { return message }

        let before = try? await source.messages(
            in    : id,
            around: message.sequence,
            before: 200,
            after : 0
        )
        return before?.last(where: \.isFromPerson)
    }

    /// Copies the chat up to `messageID` into a new one. This chat, its agent and their session stay as they are.
    func fork(from messageID: UUID) {
        let origin = conversationID
        let copy   = UUID()
        let model  = composer.modelSelection
        Task { [weak self] in
            guard let self, let cards = await self.source.fork(origin, through: messageID, into: copy) else { return }

            for card in cards {
                self.interactionsByID[card.id]        = card
                self.interactionConversation[card.id] = copy
            }
            self.draftsByConversation[copy] = ThreadDraft(modelSelection: model)
            self.lastProvider[copy]         = await self.previousProvider(in: origin)
            self.onForked?(origin, copy)
        }
    }

    /// What was said in `id` before the message just sent, for an agent that never was in it, as in a fork.
    private func withHistory(
        _ text: String,
        in id : UUID
    ) async -> String {
        guard let messages = try? await source.messages(in: id, around: .max, before: 200, after: 0)
        else { return text }

        return ConversationFork.text(text, after: messages.dropLast()) ?? text
    }

    /// Steers the current draft into the active turn. Until the agent takes it, it waits in the subcard, ahead of
    /// the queue: for the end of the response, or for `sendNow(_:)`.
    func steer() {
        guard composer.isAnswering else {
            sendOrQueue()
            return
        }
        if let message = composer.steerCurrentDraft() {
            offer(message, in: conversationID)
        }
    }

    /// Hands a steered message to the turn under way in `id`. That turn does not end before it answered what it
    /// took, so nobody sends the message a second time meanwhile.
    private func offer(_ message: QueuedDraft, in id: UUID) {
        guard offers[message.id] == nil else {
            offers[message.id] = true
            return
        }
        guard let run = runs[id], let client = run.client, let turn = run.turn, let sessionID = turn.sessionID,
              message.modelSelection.map({ $0.provider == turn.provider && $0.model == turn.model }) ?? true else { return }

        offers[message.id] = false
        Task { [weak self, comments] in
            let quotes  = await comments.refreshed(message.quotes)
            let text    = QuoteDelivery.text(of: message.text, quoting: quotes)
            let isTaken = await client.steer(sessionID: sessionID, blocks: [.text(text)])
            guard let self else { return }

            let isAskedAgain = offers.removeValue(forKey: message.id) == true
            guard isTaken else {
                if isAskedAgain, waitingSteers(in: id).contains(where: { $0.id == message.id }) { offer(message, in: id) }
                return
            }
            guard takePendingItem(message.id, isSteered: true, in: id) != nil else { return }

            comments.begin(quotes, in: turn, of: workingDirectoryProvider?(id))
            if runs[id]?.turn?.id != turn.id { comments.end(turn.id, as: .stopped) }
            let sent = await source.appendMessage(
                in       : id,
                authorID : nil,
                text     : message.text,
                delivery : .completed,
                quotes   : quotes,
                isSteered: true
            )
            comments.note(sent.id, with: quotes)
            if conversationID == id {
                transcript.refresh()
            }
        }
    }

    /// Offers again what still waits to be steered in `id`, as an agent refuses it while one of its questions is open.
    private func offerWaiting(in id: UUID) {
        for message in waitingSteers(in: id) where message.attachments.isEmpty { offer(message, in: id) }
    }

    private func waitingSteers(in id: UUID) -> [QueuedDraft] {
        id == conversationID ? composer.waitingSteered : draftsByConversation[id]?.waitingSteered ?? []
    }

    /// Interrupts the current response and immediately dispatches a waiting message, steered or queued.
    /// Leaves it safely where it is if interrupted or switched.
    func sendNow(_ itemID: UUID) {
        guard let message = composer.outgoing.first(where: { $0.id == itemID }) else { return }

        interruptAndStart(
            itemID   : itemID,
            isSteered: message.isSteered
        )
    }

    /// Cancels the response of the thread on screen, notifies the captured ACP client, and records a
    /// stopped event.
    func stop() {
        let id  = conversationID
        let run = runs[id]
        guard composer.isAnswering || run?.replyTask != nil || run?.turn != nil || run?.replacement != nil else {
            return
        }

        runs[id]?.replacement = nil
        if run?.unsent != nil {
            // Nothing of it is in the chat. A stop it was waiting for goes on, and tells its own end.
            _ = detachTurn(in: id)
            composer.isAnswering = false
            if runs[id]?.stopTask == nil {
                onTurnFinished?(id)
            }
            return
        }
        runs[id]?.stopTask?.cancel()

        let cancellation = detachTurn(in: id)
        composer.isAnswering = false
        cancelPendingInteractions(in: id)

        runs[id, default: ThreadRun()].stopTask = Task { [weak self] in
            if let cancellation {
                try? await cancellation.client.cancel(sessionID: cancellation.sessionID)
            }
            guard let self else { return }

            _ = await source.appendEvent(
                in     : id,
                type   : .executionStopped,
                summary: "Stopped"
            )
            guard !Task.isCancelled else { return }

            self.runs[id]?.stopTask = nil
            guard self.runs[id]?.turn == nil else { return }

            self.forgetRunIfIdle(id)
            if self.conversationID == id {
                self.transcript.refresh()
            }
            self.onTurnFinished?(id)
        }
    }

    /// Stops what `id` is doing and drops everything held for it; for a thread that is being deleted.
    func discardConversation(_ id: UUID) {
        runs[id]?.stopTask?.cancel()
        preopenings.removeValue(forKey: id)?.task.cancel()
        let cancellation = detachTurn(in: id)
        runs[id] = nil
        cancelPendingInteractions(in: id)
        importsByID = importsByID.filter { $0.value.conversationID != id }
        showImports()
        if let cancellation {
            Task {
                try? await cancellation.client.cancel(sessionID: cancellation.sessionID)
            }
        }

        for (interactionID, owner) in interactionConversation where owner == id {
            interactionsByID[interactionID]        = nil
            interactionConversation[interactionID] = nil
        }
        comments.forget(id)

        let dropped = draft(for: id)
        draftsByConversation[id]   = nil
        sessionsByConversation[id] = nil
        lastProvider[id]           = nil
        sessionUsage[id]           = nil
        awaitingHistory.remove(id)
        sessionBindingCandidates   = sessionBindingCandidates.filter { $0.value.conversationID != id }
        if conversationID == id {
            composer.applyDraft(ThreadDraft())
            composer.isAnswering          = false
            composer.isAwaitingPermission = false
            followComments()
        }
        // Once the draft is gone, as `forget` keeps what a draft still holds.
        if let dropped {
            forget(Self.attachments(in: [id: dropped]))
        }
        onDraftsChanged?()
        onSessionBindingsChanged?()
    }

    private func interruptAndStart(
        itemID   : UUID,
        isSteered: Bool
    ) {
        let id             = conversationID
        let hadRunningTurn = composer.isAnswering || runs[id] != nil

        runs[id]?.stopTask?.cancel()
        runs[id]?.stopTask = nil
        let cancellation = detachTurn(in: id, isReplaced: true)
        cancelPendingInteractions(in: id)

        guard hadRunningTurn else {
            guard let reserved = takePendingItem(itemID, isSteered: isSteered, in: id) else { return }

            startTurn(
                for      : reserved,
                in       : id,
                isSteered: isSteered
            )
            return
        }

        let transitionID = UUID()
        runs[id, default: ThreadRun()].replacement = transitionID
        runs[id, default: ThreadRun()].stopTask = Task { [weak self] in
            if let cancellation {
                try? await cancellation.client.cancel(sessionID: cancellation.sessionID)
            }
            guard let self else { return }

            _ = await source.appendEvent(
                in     : id,
                type   : .executionStopped,
                summary: "Stopped"
            )
            guard !Task.isCancelled,
                  self.runs[id]?.turn == nil,
                  self.runs[id]?.replacement == transitionID else {
                return
            }

            self.runs[id]?.stopTask    = nil
            self.runs[id]?.replacement = nil
            if self.conversationID == id {
                self.transcript.refresh()
            }

            guard let reserved = self.takePendingItem(itemID, isSteered: isSteered, in: id) else {
                self.forgetRunIfIdle(id)
                if self.conversationID == id {
                    self.composer.isAnswering = false
                }
                self.onTurnFinished?(id)
                return
            }
            self.startTurn(
                for      : reserved,
                in       : id,
                isSteered: isSteered
            )
        }
    }

    /// Takes a waiting message out of `id`: from the composer when on screen, from its draft when not.
    private func takePendingItem(
        _ itemID : UUID,
        isSteered: Bool,
        in id    : UUID
    ) -> QueuedDraft? {
        if id == conversationID {
            return isSteered ? composer.takeSteered(id: itemID) : composer.removeQueued(id: itemID)
        }
        let list: WritableKeyPath<ThreadDraft, [QueuedDraft]?> = isSteered ? \.waitingSteered : \.queue
        guard var draft = draftsByConversation[id],
              var waiting = draft[keyPath: list],
              let index = waiting.firstIndex(where: { $0.id == itemID }) else { return nil }

        let taken = waiting.remove(at: index)
        draft[keyPath: list]     = waiting.isEmpty ? nil : waiting
        draftsByConversation[id] = draft
        onDraftsChanged?()
        return taken
    }

    /// The message that follows a finished answer in `id`, steered ones first.
    private func takeNextItem(in id: UUID) -> (message: QueuedDraft, isSteered: Bool)? {
        let draft   = id == conversationID ? composer.captureDraft() : draftsByConversation[id]
        let steered = draft?.waitingSteered?.first
        guard let next = steered ?? draft?.queue?.first,
              let taken = takePendingItem(next.id, isSteered: steered != nil, in: id) else { return nil }

        return (taken, steered != nil)
    }

    /// Cuts the turn of `id` loose, so nothing it still reports is applied. Returns what to tell its agent.
    ///
    /// A message the chat does not hold yet goes back to the composer: to be written again, or to wait its turn
    /// when another one takes its place.
    private func detachTurn(
        in id     : UUID,
        isReplaced: Bool = false
    ) -> Cancellation? {
        guard let run = runs[id] else { return nil }

        run.replyTask?.cancel()
        runs[id]?.unsent    = nil
        runs[id]?.replyTask = nil
        runs[id]?.turn      = nil
        runs[id]?.client    = nil

        var cancellation: Cancellation?
        if let turn = run.turn {
            reportUsage(of: turn)
            Task { await acpRegistry.endTurn(turn.id) }
            // It stays until the agent is done with the turn, so a later one knows the session is not free yet.
            let adapter = turn.sessionID.flatMap { sessionID in
                adaptersByKey[SessionAdapterKey(
                    provider            : turn.provider,
                    sessionID           : sessionID,
                    connectionGeneration: turn.connectionGeneration
                )]
            }
            adapter?.detach()
            Task { [comments] in
                await adapter?.interrupt()
                // With the last words it wrote.
                comments.end(turn.id, as: .stopped)
            }
            if let sessionID = turn.sessionID, let client = run.client {
                cancellation = (client, sessionID)
            }
        }
        forgetRunIfIdle(id)
        if let unsent = run.unsent {
            giveBack(unsent.message, isSteered: unsent.isSteered, isEditable: !isReplaced, in: id)
        }
        return cancellation
    }

    private func giveBack(
        _ message : QueuedDraft,
        isSteered : Bool,
        isEditable: Bool,
        in id     : UUID
    ) {
        guard id == conversationID else {
            let list: WritableKeyPath<ThreadDraft, [QueuedDraft]?> = isSteered ? \.waitingSteered : \.queue
            var draft = draftsByConversation[id] ?? ThreadDraft()
            draft[keyPath: list]     = [message] + (draft[keyPath: list] ?? [])
            draftsByConversation[id] = draft
            onDraftsChanged?()
            return
        }
        // Its bubble has no row to land on.
        if flight.isWaiting {
            flight.finish()
        }
        composer.giveBack(message, isSteered: isSteered, isEditable: isEditable)
    }

    /// Lets go of `adapter` once the agent said all it had to say in the turn. The same key can already lead to the
    /// adapter of a later turn, which stays.
    private func retire(
        _ adapter  : ProviderTurnAdapter,
        for key    : SessionAdapterKey,
        wasPrompted: Bool = false
    ) async {
        // Without a listener nothing more is handed over.
        if wasPrompted, providerListeners[key.provider]?.generation == key.connectionGeneration {
            _ = await adapter.waitUntilDrained(within: turnEndLimit)
        }
        adapter.markDrained()
        if adaptersByKey[key] === adapter {
            adaptersByKey[key] = nil
        }
    }

    private func forgetRunIfIdle(_ id: UUID) {
        if runs[id]?.isIdle == true {
            runs[id] = nil
        }
    }

    /// Resolves pasted, dropped, or chosen attachment sources off the main actor and delivers them
    /// back to the originating conversation's draft.
    func attach(_ sources: [AttachmentSource]) {
        guard !sources.isEmpty else { return }

        let targetConversationID = conversationID
        let store                = attachmentStore
        let importID             = UUID()
        importsByID[importID] = (targetConversationID, sources.count)
        showImports()
        Task { [weak self] in
            let (files, failure) = await Self.takeIn(sources, store: store)
            // Known by the time they appear, so a card does not change under the eye.
            await self?.composer.previews.read(files)
            guard let self else { return }

            let resolved = files.map(\.attachment)
            guard self.importsByID.removeValue(forKey: importID) != nil else {
                self.forget(resolved)
                return
            }
            // Together with the cards, so the composer lets go of the files as they appear.
            self.showImports()
            if self.conversationID == targetConversationID {
                self.composer.addAttachments(resolved)
                self.composer.attachmentNotice = failure ?? self.composer.attachmentNotice
            } else {
                var stored = self.draftsByConversation[targetConversationID] ?? ThreadDraft()
                stored.attachments.append(contentsOf: resolved)
                self.draftsByConversation[targetConversationID] = stored
                self.onDraftsChanged?()
            }
        }
    }

    /// Tells the composer how many files its draft still waits for.
    private func showImports() {
        composer.filesOnTheirWay = importsByID.values.reduce(0) { sum, files in
            files.conversationID == conversationID ? sum + files.count : sum
        }
    }

    /// Makes an attachment of each source and keeps the bytes of the pasted ones, which are nowhere else.
    @concurrent
    nonisolated private static func takeIn(
        _ sources: [AttachmentSource],
        store    : AttachmentStore
    ) async -> (files: [(attachment: MessageAttachment, source: AttachmentSource)], failure: String?) {
        var files  : [(attachment: MessageAttachment, source: AttachmentSource)] = []
        var failure: String?
        for source in sources.map(ComposerPasteboard.encoded) {
            let attachment = makeAttachment(from: source)
            if case .pasted(let data, let name) = source {
                do {
                    try store.save(data, for: attachment)
                } catch {
                    failure = "Could not attach \(name): \(error.localizedDescription)"
                    continue
                }
            }
            files.append((attachment, source))
        }
        return (files, failure)
    }

    /// What `outgoing` becomes for the agent behind `client`, telling the person about the files it is only
    /// pointed to.
    private func delivery(
        of outgoing   : QueuedDraft,
        through client: any ProviderClientProtocol,
        in id         : UUID
    ) async throws(AttachmentError) -> AttachmentDelivery {
        var text = QuoteDelivery.text(of: outgoing.text, quoting: outgoing.quotes)
        if awaitingHistory.contains(id) { text = await withHistory(text, in: id) }
        let delivery = try await AttachmentDelivery.prepare(
            text        : text,
            attachments : outgoing.attachments,
            store       : attachmentStore,
            capabilities: await Self.capabilities(of: client)
        )
        if !delivery.links.isEmpty, !Task.isCancelled, conversationID == id {
            let names = delivery.links.formatted(.list(type: .and))
            composer.attachmentNotice = "\(names): sent as a path, not as content. The agent has to open it by itself."
        }
        return delivery
    }

    /// What the agent behind `client` said it supports: nothing, while it is not connected.
    private static func capabilities(of client: any ProviderClientProtocol) async -> ProviderCapabilities {
        if case .ready(_, let advertised) = await client.connectionState() { advertised } else { ProviderCapabilities() }
    }

    /// Reads again the previews of a draft that comes from an earlier launch.
    private func readMissingPreviews() {
        let files = composer.attachments.map {
            (attachment: $0, source: AttachmentSource.file(attachmentStore.url(of: $0)))
        }
        guard !files.isEmpty else { return }

        Task { [previews = composer.previews] in
            await previews.read(files)
        }
    }

    /// Deletes the pasted bytes of `attachments`, unless a draft still holds them, as a message asked again does.
    private func forget(_ attachments: [MessageAttachment]) {
        guard attachments.contains(where: { $0.path == nil }) else { return }

        let held = Set(Self.attachments(in: snapshotDrafts()).map(\.file))
        let gone = attachments.filter { !held.contains($0.file) }
        guard !gone.isEmpty else { return }

        Task.detached(priority: .utility) { [attachmentStore] in
            attachmentStore.remove(gone)
        }
    }

    private func forgetAttachments(notIn drafts: [UUID: ThreadDraft]) {
        guard prunesAttachments else { return }

        let held = Self.attachments(in: drafts)
        Task.detached(priority: .utility) { [attachmentStore, source, now = Date.now] in
            // A delivered message has no bytes left, so those of a message still here are waiting to be asked again.
            let sent = await source.messageAttachments()
            attachmentStore.prune(keeping: held + sent, olderThan: now)
        }
    }

    /// Everything the drafts hold: in the editor and waiting to be sent.
    private static func attachments(in drafts: [UUID: ThreadDraft]) -> [MessageAttachment] {
        drafts.values.flatMap { draft in
            draft.attachments + ((draft.queue ?? []) + (draft.waitingSteered ?? [])).flatMap(\.attachments)
        }
    }

    /// Shows where a quote is from: its message in the transcript, or lines of a file, wherever those are by now.
    func reveal(_ quote: MessageQuote) {
        guard let anchor = comments[quote.id]?.anchor ?? quote.anchor else { return transcript.revealQuoted(quote.messageID) }

        transcript.open(FileReference(path: anchor.path, line: anchor.lines.lowerBound))
    }

    /// The agent `id` was last with, from what is on disk when this launch has not seen one.
    private func previousProvider(in id: UUID) async -> ModelProvider? {
        if let known = lastProvider[id] { return known }

        let events = try? await source.events(inConversation: id, from: .distantPast, before: .distantFuture, limit: .max)
        if let handoff = events?.last(where: { $0.handoff != nil })?.handoff { return handoff.to }

        let bound = Set(sessionBindingCandidates.keys.filter { $0.conversationID == id }.map(\.provider))
        return bound.count == 1 ? bound.first : nil
    }

    /// Says in the chat that another agent goes on with it, over the first message that agent is given, which was
    /// sent at `date`. Only once the agent has a session, as one that could not begin took nothing over.
    private func noteHandoff(
        from previous: ModelProvider?,
        to selection : ModelSelection,
        in id        : UUID,
        at date      : Date
    ) async {
        guard let previous, previous != selection.provider else { return }

        lastProvider[id] = selection.provider
        // Nothing was said yet that another agent could go on from.
        guard let messages = try? await source.messages(in: id, around: .max, before: 200, after: 0),
              messages.contains(where: { !$0.isFromPerson }) else { return }

        await source.appendHandoff(
            ProviderHandoff(
                from : previous,
                to   : selection.provider,
                model: composer.title(of: selection)
            ),
            in: id,
            at: date
        )
    }

    private func startTurn(
        for outgoing           : QueuedDraft,
        in activeConversationID: UUID,
        isSteered              : Bool = false
    ) {
        let isShown            = activeConversationID == conversationID
        let requestedSelection = outgoing.modelSelection
            ?? (isShown ? nil : draftsByConversation[activeConversationID]?.modelSelection)
            ?? (isShown ? composer.modelSelection : composer.defaultModelSelection)
        let provider           = requestedSelection.provider
        var turn = ConversationTurn(
            conversationID: activeConversationID,
            provider      : provider
        )
        runs[activeConversationID, default: ThreadRun()].turn = turn
        runs[activeConversationID]?.client = nil
        runs[activeConversationID]?.unsent = (outgoing, isSteered)
        if isShown {
            composer.isAnswering = true
        }
        comments.begin(outgoing.quotes, in: turn, of: workingDirectoryProvider?(activeConversationID))
        onTurnStarted?(activeConversationID, provider)

        runs[activeConversationID]?.replyTask?.cancel()
        // A turn sent right after Stop waits for the stopped one to be really over.
        let stopping = runs[activeConversationID]?.stopTask
        let turnID   = turn.id
        runs[activeConversationID]?.replyTask = Task { [weak self, acpRegistry] in
            defer { Task { await acpRegistry.endTurn(turnID) } }
            await stopping?.value
            // Cut loose, the turn gave its message back (`detachTurn`).
            guard let self, self.owns(turn) else { return }
            // Before the session is, which is then what the chat was last with.
            let previous = await self.previousProvider(in: activeConversationID)
            // A comment may have waited while the lines it is on moved.
            let outgoing = outgoing.with(quotes: await self.comments.refreshed(outgoing.quotes))
            guard self.owns(turn) else { return }
            self.lastProvider[activeConversationID] = previous
            self.runs[activeConversationID]?.unsent = nil
            let sent = await source.appendMessage(
                in         : activeConversationID,
                authorID   : nil,
                text       : outgoing.text,
                delivery   : .completed,
                quotes     : outgoing.quotes,
                attachments: outgoing.attachments,
                isSteered  : isSteered
            )
            self.comments.note(sent.id, with: outgoing.quotes)
            guard self.owns(turn) else { return }
            self.transcript.refresh()

            let assistantID = UUID()
            var routed: (adapter: ProviderTurnAdapter, key: SessionAdapterKey)?

            do {
                let rawWorkspaceURL = self.workingDirectoryProvider?(activeConversationID)
                let workspaceStatus = await Task.detached(priority: .userInitiated) {
                    WorkspaceStatus.evaluate(rawWorkspaceURL)
                }.value
                guard self.owns(turn) else { return }

                guard let workspaceStatus else {
                    throw ProviderError.notReady(
                        "Choose a project folder before sending a message. CoCo will not run agents in your home folder automatically."
                    )
                }
                guard case .available(let workspaceURL) = workspaceStatus else {
                    throw ProviderError.notReady(workspaceStatus.message)
                }
                let resolvedCWD = workspaceURL.standardizedFileURL.path

                if let early = self.preopenings[activeConversationID] {
                    if early.provider == provider, early.cwd == resolvedCWD {
                        await early.task.value
                    } else {
                        // For another agent or folder than the message goes to.
                        early.task.cancel()
                        self.preopenings[activeConversationID] = nil
                    }
                    guard self.owns(turn) else { return }
                }

                let client = try await self.acpRegistry.connect(provider: provider, for: turnID)
                guard self.owns(turn) else { return }

                let generation = self.connectionGeneration(for: provider, client: client)
                turn = ConversationTurn(
                    id                  : turn.id,
                    conversationID      : turn.conversationID,
                    provider            : turn.provider,
                    connectionGeneration: generation,
                    sessionID           : nil
                )
                self.runs[activeConversationID]?.turn   = turn
                self.runs[activeConversationID]?.client = client
                self.ensureListener(for: provider, client: client, generation: generation)

                let profile = await self.acpRegistry.connectedProfile(for: provider)
                guard self.owns(turn) else { return }
                let resolvedProfilePath = profile?.executable

                var reusable = self.sessionsByConversation[activeConversationID].flatMap { existing in
                    existing.provider == provider
                        && existing.cwd == resolvedCWD
                        && existing.profilePath == resolvedProfilePath
                        && existing.connectionGeneration == generation ? existing : nil
                }
                var origin = self.origin(
                    of         : activeConversationID,
                    with       : provider,
                    wasLast    : previous == provider,
                    cwd        : resolvedCWD,
                    profilePath: resolvedProfilePath
                )
                if let session = reusable, let ending = self.adaptersByKey[session.adapterKey] {
                    // A stopped turn still talks in the session, and its words must not end up in this one. An
                    // agent that never ends it keeps the session, and this turn gets another.
                    let isFree = await ending.waitUntilDrained(within: self.turnEndLimit)
                    guard self.owns(turn) else { return }
                    if !isFree {
                        reusable = nil
                        origin   = .new
                    }
                }

                let sessionID: String
                if let reusable {
                    sessionID = reusable.sessionID
                } else {
                    self.sessionsByConversation.removeValue(forKey: activeConversationID)
                    let projectID = self.projectIDProvider?(activeConversationID)
                    let mcpServers = try await self.acpRegistry.effectiveMCPServers(
                        for         : provider,
                        projectID   : projectID,
                        capabilities: await Self.capabilities(of: client)
                    )
                    guard self.owns(turn) else { return }

                    let opened = try await client.openSession(
                        cwd       : resolvedCWD,
                        mcpServers: mcpServers,
                        from      : origin
                    )
                    guard self.owns(turn) else { return }
                    sessionID = opened.id
                    self.keep(opened, in: activeConversationID, as: LiveSessionRecord(
                        provider            : provider,
                        sessionID           : sessionID,
                        connectionGeneration: generation,
                        cwd                 : resolvedCWD,
                        profilePath         : resolvedProfilePath,
                        profileID           : nil
                    ))
                }
                self.unopenedProviders.remove(provider)
                // Also of a session opened ahead, which is the chat's only now.
                if self.sessionUsage[activeConversationID] == nil {
                    self.sessionUsage[activeConversationID] = SessionUsage(provider: provider)
                }
                if let remoteID = await client.remoteSessionID(for: sessionID),
                   !remoteID.isEmpty {
                    guard self.owns(turn) else { return }
                    self.recordSessionBinding(
                        conversationID: activeConversationID,
                        provider      : provider,
                        remoteID      : remoteID,
                        profilePath   : resolvedProfilePath,
                        cwd           : resolvedCWD,
                        selection     : requestedSelection
                    )
                }
                guard self.owns(turn) else { return }

                // Reconcile advertised session options and apply the requested selection without
                // silently swapping models on rejection (`COCO-009`).
                // The tool that carries an API profile only knows its own maker's models, not the server's.
                let told       = await client.sessionOptions(sessionID: sessionID)
                let advertised = APIProfileKind(provider: provider) == nil
                    ? told
                    : ProviderSessionOptions(permissionModes: told.permissionModes)
                guard self.owns(turn) else { return }
                if self.conversationID == activeConversationID {
                    self.composer.applyLiveSessionOptions(advertised, for: provider)
                }

                do {
                    try await client.configureSession(
                        sessionID: sessionID,
                        selection: requestedSelection
                    )
                    guard self.owns(turn) else { return }
                    if self.conversationID == activeConversationID {
                        self.composer.activeSessionSelection = requestedSelection
                    }
                } catch {
                    guard self.owns(turn) else { return }
                    if self.conversationID == activeConversationID {
                        self.composer.catalogueErrorByProvider[provider] = "Model option rejected: \(error.localizedDescription)"
                    }
                    throw error
                }

                turn.sessionID = sessionID
                self.runs[activeConversationID]?.turn = turn
                let resolvedKey = SessionAdapterKey(
                    provider            : provider,
                    sessionID           : sessionID,
                    connectionGeneration: generation
                )

                await self.noteHandoff(from: previous, to: requestedSelection, in: activeConversationID, at: sent.createdAt)
                guard self.owns(turn) else { return }

                let adapter = ProviderTurnAdapter(
                    store         : self.source,
                    conversationID: activeConversationID,
                    assistantID   : assistantID,
                    onToolStarted : { [weak self] in
                        guard let self, self.conversationID == activeConversationID else { return }
                        self.composer.noteToolStarted()
                    },
                    onWords       : { [comments = self.comments] text, message, goesOn in
                        comments.hear(text, in: message, of: turnID, goesOn: goesOn)
                    },
                    onRefresh     : { [weak self] in
                        guard let self, self.conversationID == activeConversationID else { return }
                        self.transcript.refresh()
                    }
                )
                self.adaptersByKey[resolvedKey] = adapter
                routed = (adapter, resolvedKey)
                await adapter.beginTurn()
                guard self.owns(turn) else {
                    await self.retire(adapter, for: resolvedKey)
                    return
                }

                let delivery = try await self.delivery(of: outgoing, through: client, in: activeConversationID)
                guard self.owns(turn) else {
                    await self.retire(adapter, for: resolvedKey)
                    return
                }

                turn.promptedAt = .now
                turn.model      = requestedSelection.model
                self.lastProvider[activeConversationID] = provider
                self.sessionUsage[activeConversationID]?.ask(requestedSelection.model)
                self.runs[activeConversationID]?.turn = turn

                let stopReason = try await client.prompt(
                    sessionID: sessionID,
                    blocks   : delivery.blocks
                )
                await self.retire(adapter, for: resolvedKey, wasPrompted: true)
                // Another session may have begun since, which knows nothing of this one.
                if self.sessionsByConversation[activeConversationID]?.adapterKey == resolvedKey {
                    self.awaitingHistory.remove(activeConversationID)
                }
                guard self.owns(turn) else { return }
                // Only now the agent has them: a message that failed or was stopped keeps its pasted images.
                self.forget(outgoing.attachments)

                await adapter.finishIfNeeded(stopReason: stopReason)
                let usage = await client.lastTurnUsage(for: sessionID)
                guard self.owns(turn) else { return }

                if let remoteID = await client.remoteSessionID(for: sessionID),
                   !remoteID.isEmpty {
                    guard self.owns(turn) else { return }
                    self.recordSessionBinding(
                        conversationID: activeConversationID,
                        provider      : provider,
                        remoteID      : remoteID,
                        profilePath   : resolvedProfilePath,
                        cwd           : resolvedCWD,
                        selection     : requestedSelection
                    )
                }

                guard self.owns(turn) else { return }

                // Cut short, the answer is like a failed one: what waits is not sent on top of it.
                guard ProviderTurnAdapter.shortfall(of: stopReason) == nil else {
                    self.comments.end(turnID, as: .failed)
                    self.endTurn(in: activeConversationID)
                    self.reportUsage(of: turn, failed: true, usage: usage)
                    self.onTurnFailed?(TurnFailure(conversationID: activeConversationID, provider: provider, error: nil))
                    return
                }
                let next = self.takeNextItem(in: activeConversationID)

                self.comments.end(turnID, as: .answered)
                self.endTurn(in: activeConversationID)
                self.reportUsage(of: turn, usage: usage)
                self.onTurnFinished?(activeConversationID)
                self.onAnswered?(activeConversationID)

                if let next {
                    self.startTurn(
                        for      : next.message,
                        in       : activeConversationID,
                        isSteered: next.isSteered
                    )
                }
            } catch {
                if let routed {
                    await routed.adapter.interrupt()
                    await self.retire(routed.adapter, for: routed.key, wasPrompted: turn.promptedAt != nil)
                }
                guard self.owns(turn) else { return }
                let profile = await self.acpRegistry.connectedProfile(for: provider)
                var usage: TurnUsage?
                if turn.promptedAt != nil,
                   let client = self.runs[activeConversationID]?.client,
                   let sessionID = turn.sessionID {
                    usage = await client.lastTurnUsage(for: sessionID)
                }
                if case ProviderError.signInRequired = error {
                    self.unopenedProviders.insert(provider)
                    await self.acpRegistry.endSignedOutTurn(turnID)
                }
                guard self.owns(turn) else { return }

                let (detail, suggestions) = Self.formatError(error, profile: profile)
                _ = await self.source.appendEvent(
                    in         : activeConversationID,
                    authorID   : assistantID,
                    type       : .executionFailed,
                    summary    : "Failed",
                    detail     : detail,
                    suggestions: suggestions
                )
                guard self.owns(turn) else { return }

                self.transcript.refresh()
                self.comments.end(turnID, as: .failed)
                self.endTurn(in: activeConversationID)
                self.reportUsage(of: turn, failed: true, usage: usage)
                self.onTurnFailed?(TurnFailure(
                    conversationID: activeConversationID,
                    provider      : provider,
                    error         : error as? ProviderError
                ))
            }
        }
    }

    /// Clears a turn that came to its own end, answered or failed.
    private func endTurn(in id: UUID) {
        runs[id]?.turn      = nil
        runs[id]?.client    = nil
        runs[id]?.replyTask = nil
        forgetRunIfIdle(id)
        // An agent that died while asking is no longer waiting.
        cancelPendingInteractions(in: id)
        if conversationID == id {
            composer.isAnswering = false
        }
    }

    /// From now on `id` goes on in `session`.
    private func keep(
        _ opened  : OpenedSession,
        in id     : UUID,
        as session: LiveSessionRecord
    ) {
        // One that knows nothing is told, whoever answered in this chat before it.
        if opened.remembers {
            awaitingHistory.remove(id)
        } else {
            awaitingHistory.insert(id)
        }
        sessionsByConversation[id] = session
        // It counts from its first message.
        sessionUsage[id] = nil
        if conversationID == id { showCommands() }
    }

    /// Offers in the composer what the agent of the chat on screen offers, when that has a session.
    private func showCommands() {
        guard let session = sessionsByConversation[conversationID] else { return }

        composer.offerCommands(commandsBySession[session.adapterKey] ?? [], of: session.provider)
    }

    // MARK: - Opening ahead

    /// Opens the session of a new chat once the person pauses in writing its first message.
    private func preopenSoon() {
        let id = conversationID
        guard let preopenDelay, preopenings[id]?.cwd == nil else { return }

        preopenings.removeValue(forKey: id)?.task.cancel()
        guard composer.hasText, transcript.isEmpty, runs[id] == nil else { return }

        let provider = composer.modelSelection.provider
        let task     = Task { [weak self] in
            try? await Task.sleep(for: preopenDelay)
            guard !Task.isCancelled else { return }

            await self?.preopen(id, with: provider)
        }
        preopenings[id] = Preopening(provider: provider, task: task)
    }

    /// Lets go of what is not a session yet: nobody is writing any more, as when the window closes.
    func stopPreopening() {
        for preopening in preopenings.values { preopening.task.cancel() }
        preopenings.removeAll()
    }

    /// Has agents opened ahead again that could not be: something changed since, as a sign-in does.
    func retryPreopening(with providers: Set<ModelProvider>) {
        unopenedProviders.subtract(providers)
    }

    /// Fails without a word: the message that needs the session tries again, and tells.
    private func preopen(_ id: UUID, with provider: ModelProvider) async {
        guard let own = preopenings[id]?.id else { return }
        defer { if preopenings[id]?.id == own { preopenings[id] = nil } }

        // Written still, or sent by now and waiting for this.
        func isWanted() -> Bool {
            guard !Task.isCancelled else { return false }
            if let turn = runs[id]?.turn { return turn.provider == provider }

            return conversationID == id && composer.hasText && composer.modelSelection.provider == provider
        }
        let folder = workingDirectoryProvider?(id)
        let status = await Task.detached { WorkspaceStatus.evaluate(folder) }.value
        guard isWanted(), runs[id] == nil, case .available(let url) = status,
              composer.offeredProviders.contains(provider), !unopenedProviders.contains(provider),
              await acpRegistry.canPreopen(provider),
              // What was said before has a session to go on in, or has to be told to a new one.
              let past = try? await source.messages(in: id, around: .max, before: 1, after: 0), past.isEmpty,
              isWanted(), runs[id] == nil else { return }

        let cwd = url.standardizedFileURL.path
        if let known = sessionsByConversation[id], known.provider == provider, known.cwd == cwd { return }

        preopenings[id]?.cwd = cwd
        do {
            let client = try await acpRegistry.connect(provider: provider)
            guard isWanted() else { return }

            let generation = connectionGeneration(for: provider, client: client)
            ensureListener(for: provider, client: client, generation: generation)
            let profile = await acpRegistry.connectedProfile(for: provider)
            let servers = try await acpRegistry.effectiveMCPServers(
                for         : provider,
                projectID   : projectIDProvider?(id),
                capabilities: await Self.capabilities(of: client)
            )
            guard isWanted() else { return }

            let opened = try await client.openSession(cwd: cwd, mcpServers: servers, from: .new)
            // ponytail: one nobody wants by now stays with its agent, which has no call to close it. Claude ends the
            // processes of all but two idle ones; close it here when agents get such a call.
            guard !Task.isCancelled else { return }

            keep(opened, in: id, as: LiveSessionRecord(
                provider            : provider,
                sessionID           : opened.id,
                connectionGeneration: generation,
                cwd                 : cwd,
                profilePath         : profile?.executable,
                profileID           : nil
            ))
            // It has told its models by now, and a message may be long in coming. Those of an API profile are its
            // server's, which the tool that carries it does not know.
            let told = await client.sessionOptions(sessionID: opened.id)
            if conversationID == id, APIProfileKind(provider: provider) == nil {
                composer.applyLiveSessionOptions(told, for: provider)
            }
        } catch {
            if !Task.isCancelled { unopenedProviders.insert(provider) }
        }
    }

    /// The session `provider` goes on in when it was the last to answer in `id`, from an earlier launch or before its
    /// agent went away. Whoever comes back after another agent does not know what was said meanwhile, and begins anew.
    private func origin(
        of id        : UUID,
        with provider: ModelProvider,
        wasLast      : Bool,
        cwd          : String,
        profilePath  : String?
    ) -> SessionOrigin {
        let key = SessionBindingKey(conversationID: id, provider: provider, cwd: cwd)
        guard wasLast, let binding = sessionBindingCandidates[key], binding.profilePath == profilePath else { return .new }

        return .resume(binding.sessionID)
    }

    /// Asks the agent itself which models it offers. Without an answer those CoCo knows beforehand stay, and the picker
    /// says why.
    private func listModels(of provider: ModelProvider) {
        Task { [weak composer, acpRegistry] in
            do throws(ProviderError) {
                let told = try await acpRegistry.listModels(of: provider)
                composer?.showModels(told.availableModels, of: provider, current: told.modelID)
            } catch {
                composer?.noteUnlisted(provider, because: error)
            }
        }
    }

    /// Tells the composer the permission modes of its agent, until a session says them itself.
    func offerPermissionModes() async {
        let provider = composer.modelSelection.provider
        guard let bridge = await acpRegistry.connectedProfile(for: provider)?.bridge,
              composer.permissionModesByProvider[provider] == nil else { return }

        composer.permissionModesByProvider[provider] = PermissionModes.known(to: bridge)
    }

    private func recordSessionBinding(
        conversationID: UUID,
        provider      : ModelProvider,
        remoteID      : String,
        profilePath   : String?,
        cwd           : String,
        selection     : ModelSelection
    ) {
        let binding = PersistedConversationSnapshot.SessionBinding(
            conversationID    : conversationID,
            provider          : provider,
            sessionID         : remoteID,
            profilePath       : profilePath,
            cwd               : cwd,
            profileID         : nil,
            accountID         : nil,
            lastKnownMessageID: nil,
            modelSelection    : selection
        )
        let key = SessionBindingKey(binding: binding)
        guard sessionBindingCandidates[key] != binding else { return }

        sessionBindingCandidates[key] = binding
        onSessionBindingsChanged?()
    }

    private func connectionGeneration(
        for provider: ModelProvider,
        client      : any ProviderClientProtocol
    ) -> UUID {
        let candidateObject = client as AnyObject
        if let existing = activeClientByProvider[provider] {
            let existingObject = existing.client as AnyObject
            if type(of: client) == type(of: existing.client),
               existingObject === candidateObject,
               providerListeners[provider] != nil {
                return existing.generation
            }
        }
        let generation = UUID()
        providerListeners[provider]?.task.cancel()
        providerListeners[provider] = nil
        activeClientByProvider[provider] = (client, generation)
        return generation
    }

    /// The chat whose turn is under way in `sessionID`. Only such a one can be asked, and only for itself: a session
    /// nobody knows must not borrow the chat on screen, its folder and its rules.
    private func owner(
        ofSession sessionID: String,
        provider           : ModelProvider?
    ) -> (conversationID: UUID, turn: ConversationTurn)? {
        for (id, run) in runs {
            guard let turn = run.turn, turn.sessionID == sessionID, provider == nil || provider == turn.provider else { continue }

            return (id, turn)
        }
        return nil
    }

    private func isAwaitingPerson(in id: UUID) -> Bool {
        awaitingPermission[id] != nil || openQuestions.values.contains(id)
    }

    private func tellAwaiting(in id: UUID) {
        let isAwaiting = isAwaitingPerson(in: id)
        if conversationID == id {
            composer.isAwaitingPermission = isAwaiting
        }
        onAwaitingChange?(id, isAwaiting)
    }

    /// Shows the question of an agent as a card in the chat it is working in, whichever is on screen.
    private func askQuestion(
        _ question  : AgentInteraction,
        in sessionID: String,
        of provider : ModelProvider
    ) {
        guard let owner = owner(ofSession: sessionID, provider: provider)?.conversationID else {
            permissionBridge.settle(question.id, with: .cancelled)
            noteRefusal(of: "question", correlationID: nil, provider: provider)
            return
        }

        interactionsByID[question.id]        = question
        interactionConversation[question.id] = owner
        openQuestions[question.id]           = owner
        tellAwaiting(in: owner)
        Task { [weak self] in
            // Gone with its chat, or already settled, which it then says.
            guard let self, let card = interactionsByID[question.id] else { return }

            _ = await source.appendInteraction(
                card,
                in      : owner,
                authorID: UUID()
            )
            if conversationID == owner {
                transcript.refresh()
            }
        }
    }

    private func handleQuestionSettled(
        _ questionID: UUID,
        resolution  : AgentInteraction.Resolution
    ) {
        // Settled from anywhere but its card, the card must not stay there to be answered.
        if let card = interactionsByID[questionID], card.isPending {
            applyInteractionResolution(resolution, to: card)
        }
        guard let owner = openQuestions.removeValue(forKey: questionID) else { return }

        tellAwaiting(in: owner)
    }

    private func handlePermissionRequest(_ request: ProviderPermissionRequest) {
        guard let (targetConversation, turn) = owner(ofSession: request.sessionID, provider: request.provider) else {
            refuse(request)
            return
        }

        let activeProv  = request.provider ?? turn.provider
        let projectPath = sessionsByConversation[targetConversation]?.cwd
        let targets     = request.toolCall?.targetLines ?? []
        let interaction = AgentInteraction(
            kind: .permission(
                requestID: request.requestID,
                toolKind : request.toolCall?.kind,
                toolTitle: request.toolCall?.heading ?? "Permission requested",
                detail   : targets.isEmpty ? nil : targets.joined(separator: "\n"),
                options  : request.options
            )
        )
        interactionsByID[interaction.id]        = interaction
        interactionConversation[interaction.id] = targetConversation
        requestsByInteraction[interaction.id]   = request

        Task { [weak self] in
            guard let self else { return }

            // Check strictly scoped saved rules before prompting the user.
            let matchedOptionID = await self.permissionPolicy.evaluate(
                provider   : activeProv,
                projectPath: projectPath,
                request    : request
            )
            if matchedOptionID == nil {
                let canRemember = await self.permissionPolicy.canRemember(request, projectPath: projectPath)
                self.interactionsByID[interaction.id]?.canRemember = canRemember
            }
            // It may have been withdrawn while the rules were read.
            if matchedOptionID == nil, self.permissionBridge.isPending(request) {
                self.awaitingPermission[targetConversation] = request
                self.tellAwaiting(in: targetConversation)
            }
            _ = await self.source.appendInteraction(
                self.interactionsByID[interaction.id] ?? interaction,
                in      : targetConversation,
                authorID: UUID()
            )
            if self.conversationID == targetConversation {
                self.transcript.refresh()
            }
            if let matchedOptionID {
                self.resolvePermissionInteraction(
                    interactionID: interaction.id,
                    optionID     : matchedOptionID
                )
            }
        }
    }

    private func refuse(_ request: ProviderPermissionRequest) {
        permissionBridge.respond(to: request, optionID: nil)
        guard let provider = request.provider else { return }

        let correlationID: String = switch request.requestID {
            case .int(let number): String(number)
            case .string(let text): text
        }
        noteRefusal(of: "session/request_permission", correlationID: correlationID, provider: provider)
    }

    private func noteRefusal(
        of kind      : String,
        correlationID: String?,
        provider     : ModelProvider
    ) {
        let diagnostics = acpRegistry.diagnostics
        Task {
            await diagnostics.record(
                ProviderDiagnosticEvent(
                    provider       : provider,
                    phase          : .permission,
                    direction      : .incoming,
                    kind           : kind,
                    correlationID  : correlationID,
                    outcome        : "refused: no running turn owns the session",
                    withheldContent: true
                )
            )
        }
    }

    private func handlePermissionSettled(
        _ request: ProviderPermissionRequest,
        optionID : String?
    ) {
        // Settled from anywhere but its card, the card must not stay there to be pressed.
        if let interactionID = requestsByInteraction.first(where: { $0.value == request })?.key {
            requestsByInteraction[interactionID] = nil
            if let card = interactionsByID[interactionID], card.isPending {
                applyInteractionResolution(
                    Self.resolution(for: optionID, among: request.options),
                    to: card
                )
            }
        }
        guard let id = awaitingPermission.first(where: { $0.value == request })?.key else { return }

        awaitingPermission[id] = nil
        tellAwaiting(in: id)
    }

    private func handleInteractionAction(_ action: AgentInteractionAction) {
        switch action {
        case .choosePermission(let interactionID, let optionID):
            resolvePermissionInteraction(
                interactionID: interactionID,
                optionID     : optionID
            )
        case .rememberPermission(let interactionID, let decision):
            rememberPermission(
                interactionID: interactionID,
                decision     : decision
            )
        case .submitQuestion(let interactionID, let optionIDs, let otherText):
            resolveQuestionInteraction(
                interactionID: interactionID,
                optionIDs    : optionIDs,
                otherText    : otherText
            )
        case .cancel(let interactionID):
            guard let existing = interactionsByID[interactionID], existing.isPending else { return }

            if existing.isPermission {
                resolvePermissionInteraction(
                    interactionID: interactionID,
                    optionID     : nil
                )
            } else {
                applyInteractionResolution(
                    .cancelled,
                    to: existing
                )
                composer.requestFocus()
            }
        case .toggleCollapse(let interactionID):
            guard var existing = interactionsByID[interactionID], existing.isResolved else { return }

            existing.isCollapsed.toggle()
            interactionsByID[interactionID] = existing
            let targetConversation = interactionConversation[interactionID] ?? conversationID
            Task { [weak self] in
                guard let self else { return }

                await self.source.updateInteraction(
                    existing,
                    in: targetConversation
                )
                self.transcript.interactionUpdated(existing)
            }
        }
    }

    /// Saves the rule the person asked for, then answers this request once. The rule comes first, so that it
    /// already holds for what the session asked next.
    private func rememberPermission(
        interactionID: UUID,
        decision     : ProviderPermissionRule.Decision
    ) {
        guard let owner = interactionConversation[interactionID],
              let turn = runs[owner]?.turn,
              let projectPath = sessionsByConversation[owner]?.cwd,
              let request = requestsByInteraction[interactionID],
              permissionBridge.isPending(request),
              let option = request.options.narrowest(for: decision) else { return }

        Task { [weak self] in
            guard let self else { return }

            await self.permissionPolicy.remember(
                decision,
                provider   : request.provider ?? turn.provider,
                projectPath: projectPath,
                request    : request
            )
            self.resolvePermissionInteraction(
                interactionID: interactionID,
                optionID     : option.optionID
            )
        }
    }

    private func resolvePermissionInteraction(
        interactionID: UUID,
        optionID     : String?
    ) {
        guard let existing = interactionsByID[interactionID],
              case .permission(_, _, _, _, let options) = existing.kind,
              existing.isPending else { return }

        // An answer the agent no longer waits for is not one, whatever was pressed.
        let request   = requestsByInteraction.removeValue(forKey: interactionID)
        let isTooLate = request.map { !permissionBridge.respond(to: $0, optionID: optionID) } ?? false
        applyInteractionResolution(
            Self.resolution(for: isTooLate ? nil : optionID, among: options),
            to: existing
        )
    }

    private static func resolution(
        for optionID : String?,
        among options: [ProviderPermissionOption]
    ) -> AgentInteraction.Resolution {
        guard let optionID else { return .cancelled }

        let matched = options.first { $0.optionID == optionID }
        let label   = matched?.name ?? optionID
        return switch matched?.kind {
        case .rejectOnce, .rejectAlways: .denied(optionID: optionID, label: label)
        default:                         .approved(optionID: optionID, label: label)
        }
    }

    private func resolveQuestionInteraction(
        interactionID: UUID,
        optionIDs    : [String],
        otherText    : String?
    ) {
        guard let existing = interactionsByID[interactionID],
              case .question(_, _, let options, _, _) = existing.kind,
              existing.isPending else { return }

        // The agent named them, and may have named two alike.
        let lookup = Dictionary(options.map { ($0.id, $0.label) }) { first, _ in first }
        let labels = optionIDs.compactMap { lookup[$0] }
        let resolution = AgentInteraction.Resolution.answered(
            optionIDs: optionIDs,
            labels   : labels,
            otherText: otherText
        )
        applyInteractionResolution(
            resolution,
            to: existing
        )
        // The card had the keyboard, and has nothing more to do with it.
        composer.requestFocus()
    }

    private func applyInteractionResolution(
        _ resolution: AgentInteraction.Resolution,
        to existing : AgentInteraction
    ) {
        var updated         = existing
        updated.resolution  = resolution
        updated.resolvedAt  = Date()
        // Answered, it stays as it is until the person folds it.
        updated.isCollapsed = resolution == .cancelled
        interactionsByID[updated.id] = updated

        let targetConversation = interactionConversation[updated.id] ?? conversationID
        Task { [weak self] in
            guard let self else { return }

            await self.source.updateInteraction(
                updated,
                in: targetConversation
            )
            self.transcript.interactionUpdated(updated)
        }
        permissionBridge.settle(updated.id, with: resolution)
    }

    private func cancelPendingInteractions(in conversationID: UUID) {
        let pending = interactionsByID.values.filter {
            $0.isPending && interactionConversation[$0.id] == conversationID
        }
        for existing in pending {
            if existing.isPermission {
                resolvePermissionInteraction(interactionID: existing.id, optionID: nil)
            } else {
                applyInteractionResolution(.cancelled, to: existing)
            }
        }
    }

    private func ensureListener(
        for provider: ModelProvider,
        client      : any ProviderClientProtocol,
        generation  : UUID
    ) {
        if let existing = providerListeners[provider], existing.generation == generation {
            return
        }
        providerListeners[provider]?.task.cancel()

        let stream = client.updates
        let task = Task { [weak self] in
            for await update in stream {
                guard let self else { break }

                if case .limitsUpdated(let limits) = update { self.onLimitsUpdated?(provider, limits) }
                if let sessionID = Self.sessionID(of: update) {
                    let key = SessionAdapterKey(
                        provider            : provider,
                        sessionID           : sessionID,
                        connectionGeneration: generation
                    )
                    if case .commandsOffered(_, let commands) = update {
                        self.commandsBySession[key] = commands
                        if self.sessionsByConversation[self.conversationID]?.adapterKey == key { self.showCommands() }
                    }
                    if let adapter = self.adaptersByKey[key] {
                        if !adapter.isDetached {
                            if case .questionsSettled = update { self.offerWaiting(in: adapter.conversationID) }
                            // It answers, so it has what it was told.
                            if self.runs[adapter.conversationID]?.turn?.promptedAt != nil {
                                self.awaitingHistory.remove(adapter.conversationID)
                            }
                            self.noteContext(update, in: adapter.conversationID)
                        }
                        await adapter.consume(update)
                    }
                }
            }
            guard let self else { return }
            self.commandsBySession = self.commandsBySession.filter { $0.key.connectionGeneration != generation }
            // Nobody hands them anything more.
            for (key, adapter) in self.adaptersByKey where key.connectionGeneration == generation {
                adapter.markDrained()
            }
            guard self.providerListeners[provider]?.generation == generation else { return }
            self.providerListeners[provider] = nil
        }
        providerListeners[provider] = (generation, task)
    }

    private static func sessionID(of update: ProviderSessionUpdate) -> String? {
        switch update {
        case .agentMessageChunk(let id, _),
             .agentMessageEnded(let id),
             .agentThoughtChunk(let id, _),
             .toolCall(let id, _),
             .toolCallUpdate(let id, _),
             .plan(let id, _),
             .questionsSettled(let id),
             .commandsOffered(let id, _),
             .contextUpdated(let id, _, _),
             .contextCompacted(let id),
             .notice(let id, _),
             .costUpdated(let id, _),
             .turnCompleted(let id, _):
            id
        case .permissionRequested(let request):
            request.sessionID
        case .connectionStateChanged, .limitsUpdated:
            nil
        }
    }

    private static func formatError(
        _ error: any Error,
        profile: ProviderProfile?
    ) -> (detail: String, suggestions: [TerminalCommandSuggestion]) {
        switch error {
        case ProviderError.signInRequired(let provider):
            guard APIProfileKind(provider: provider) == nil else {
                return ("\(provider.title) did not accept the API key. Check it in Settings → Providers.", [])
            }
            guard let loginHint = profile?.loginHint else {
                return ("Sign in to \(provider.title) with its own app, then send your message again.", [])
            }
            return (
                "Sign in to \(provider.title) in Terminal, then send your message again.",
                [TerminalCommandSuggestion(label: "Sign in", command: loginHint)]
            )
        case ProviderError.rpcError(let code, let message) where code == ProviderError.authRequired:
            if let loginHint = profile?.loginHint {
                return (
                    "\(message). Authenticate in Terminal, then send your message again.",
                    [
                        TerminalCommandSuggestion(
                            label  : "Login",
                            command: loginHint,
                            note   : "Sign in to \(profile?.displayName ?? "this provider") and retry."
                        ),
                    ]
                )
            }
            return (message, [])
        case ProviderError.executableNotFound(let name):
            let locate = ShellWords.quoted(Self.expanded(name)).map {
                TerminalCommandSuggestion(
                    label  : "Locate",
                    command: "which \($0)",
                    note   : "Check whether \(name) is installed and reachable in your shell."
                )
            }
            return (
                "Could not find `\(name)` on PATH. Check your installation or configure an explicit path in Settings → Providers.",
                [locate].compactMap(\.self)
            )
        case ProviderError.timeout(let method):
            var chips: [TerminalCommandSuggestion] = []
            if let executable = profile?.executable, let word = ShellWords.quoted(Self.expanded(executable)) {
                chips.append(
                    TerminalCommandSuggestion(
                        label  : "Check CLI",
                        command: "\(word) --version",
                        note   : "Verify the CLI responds without hanging."
                    )
                )
            }
            return (
                "Timed out waiting for `\(method)`. The agent took too long to respond.",
                chips
            )
        case ProviderError.transportFailed(let detail):
            var chips: [TerminalCommandSuggestion] = []
            if let loginHint = profile?.loginHint {
                chips.append(
                    TerminalCommandSuggestion(
                        label  : "Login",
                        command: loginHint,
                        note   : "Re-authenticate if the session expired."
                    )
                )
            }
            return (detail, chips)
        default:
            return (error.localizedDescription, [])
        }
    }

    /// The path `StdioACPTransport` looks for: in quotes, the shell leaves a `~` as it is.
    nonisolated private static func expanded(_ executable: String) -> String {
        executable.contains("/") ? (executable as NSString).expandingTildeInPath : executable
    }

    nonisolated private static func makeAttachment(from source: AttachmentSource) -> MessageAttachment {
        let fileName      = source.name
        let pathExtension = (fileName as NSString).pathExtension.lowercased()
        let kind          = attachmentKind(forExtension: pathExtension)
        let byteCount     = switch source {
            case .file(let url):
                fileSize(at: url)
            case .pasted(let data, _):
                data.count
        }
        var path: String?
        if case .file(let url) = source {
            path = url.path
        }
        return MessageAttachment(
            name     : fileName,
            kind     : kind,
            byteCount: byteCount,
            file     : "\(UUID().uuidString).\(kind.fileExtension)",
            path     : path
        )
    }

    nonisolated private static func attachmentKind(forExtension pathExtension: String) -> AttachmentKind {
        switch pathExtension {
            case "png":
                .png
            case "jpg", "jpeg":
                .jpeg
            case "gif":
                .gif
            case "webp":
                .webp
            case "pdf":
                .pdf
            default:
                .text
        }
    }

    // Absence of size metadata defaults to zero rather than blocking attachment creation.
    nonisolated private static func fileSize(at url: URL) -> Int {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return values?.fileSize ?? 0
    }
}
#endif
