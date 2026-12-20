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
    let assistantName : String
    let transcript    : TranscriptController
    let composer      : ComposerViewModel

    /// Called once when the first message is sent in an empty chat so the shell can file the thread.
    var onFirstMessage: ((_ conversationID: UUID, _ firstText: String) -> Void)?

    /// Called when a live response finishes so the sidebar can update the thread's status.
    var onTurnFinished: ((_ conversationID: UUID) -> Void)?

    /// Called when a live response fails so the sidebar can mark the thread as errored.
    var onTurnFailed: ((_ conversationID: UUID) -> Void)?

    /// Called when a live response starts running so the sidebar can show the working status.
    var onTurnStarted: ((_ conversationID: UUID) -> Void)?

    /// Called when an ACP agent requests or resolves user approval for a tool call.
    var onPermissionChange: ((_ conversationID: UUID, _ request: ACPPermissionRequest?) -> Void)?

    /// Supplies the working directory (`cwd`) passed into ACP `session/new`.
    var workingDirectoryProvider: ((_ conversationID: UUID) -> URL?)?

    /// Supplies the owning project ID so per-project MCP overrides apply accurately.
    var projectIDProvider: ((_ conversationID: UUID) -> UUID?)?

    /// Optional hook to run a recovery command inside an embedded terminal; defaults to copying it.
    var onRunTerminalCommand: ((TerminalCommandSuggestion) -> Void)?

    /// Called whenever per-thread composer drafts change (e.g., on thread switch).
    var onDraftsChanged: (([UUID: ThreadDraft]) -> Void)?

    /// Called whenever a provider-scoped remote session binding is recorded or updated.
    var onSessionBindingsChanged: (([PersistedConversationSnapshot.SessionBinding]) -> Void)?

    /// Pending approval request emitted by the active ACP agent, when any.
    var pendingPermission: ACPPermissionRequest? {
        permissionBridge.pendingRequest
    }

    /// Carries each sent message from the composer to its bubble in the transcript.
    let flight = SentBubbleFlight()

    var preferences: ConversationPreferences

    private let source          : any ConversationStore
    private let workspace       : any WorkspaceOpening
    private let acpRegistry     : ACPProviderRegistry
    private let permissionBridge: ACPPermissionBridge
    private let permissionPolicy: ACPPermissionPolicy

    private struct LiveSessionRecord: Sendable {
        let provider            : ModelProvider
        let sessionID           : String
        let connectionGeneration: UUID
        let cwd                 : String
        let profilePath         : String?
        let profileID           : UUID?
    }

    private struct PendingReplacement: Sendable {
        let id            : UUID
        let conversationID: UUID
        let itemID        : UUID
        let isSteered     : Bool
    }

    private struct DetachedTurn {
        let turn      : ConversationTurn?
        let client    : (any ACPClientProtocol)?
        let adapterKey: SessionAdapterKey?
        let wasActive : Bool
    }

    private var hasSeededSample          = false
    private var loadTask                 : Task<Void, Never>?
    private var replyTask                : Task<Void, Never>?
    private var stopTask                 : Task<Void, Never>?
    private var activeTurn               : ConversationTurn?
    private var activeClient             : (any ACPClientProtocol)?
    private var pendingReplacement       : PendingReplacement?
    private var activeClientByProvider   : [ModelProvider: (client: any ACPClientProtocol, generation: UUID)] = [:]
    private var sessionsByConversation   : [UUID: LiveSessionRecord] = [:]
    private var sessionBindingCandidates : [SessionBindingKey: PersistedConversationSnapshot.SessionBinding] = [:]
    private var draftsByConversation     : [UUID: ThreadDraft] = [:]
    private var adaptersByKey            : [SessionAdapterKey: ACPTurnAdapter] = [:]
    private var providerListeners        : [ModelProvider: (generation: UUID, task: Task<Void, Never>)] = [:]
    private var interactionsByID         : [UUID: AgentInteraction] = [:]
    private var interactionIDByRequest   : [Int: UUID] = [:]
    private var questionContinuations    : [UUID: CheckedContinuation<AgentInteraction.Resolution, Never>] = [:]
    private var permissionConversation   : UUID?

    init(
        conversationID  : UUID,
        assistantName   : String = "CoCo",
        source          : any ConversationStore,
        workspace       : any WorkspaceOpening,
        acpRegistry     : ACPProviderRegistry? = nil,
        permissionBridge: ACPPermissionBridge? = nil,
        permissionPolicy: ACPPermissionPolicy = ACPPermissionPolicy(),
        preferences     : ConversationPreferences = ConversationPreferences()
    ) {
        let resolvedBridge = permissionBridge ?? ACPPermissionBridge()
        let resolvedRegistry = acpRegistry ?? ACPProviderRegistry(permissionHandler: resolvedBridge)

        self.conversationID   = conversationID
        self.assistantName    = assistantName
        self.source           = source
        self.workspace        = workspace
        self.acpRegistry      = resolvedRegistry
        self.permissionBridge = resolvedBridge
        self.permissionPolicy = permissionPolicy
        self.preferences      = preferences
        self.composer         = ComposerViewModel(recipient: assistantName)
        self.transcript       = TranscriptController(
            source   : source,
            workspace: workspace
        )

        composer.onDraftChanged = { [weak self] in
            guard let self else { return }
            self.onDraftsChanged?(self.snapshotDrafts())
        }

        resolvedBridge.onChange = { [weak self] request in
            guard let self else { return }

            self.handlePermissionBridgeChange(request)
        }

        transcript.onInteractionAction = { [weak self] action in
            self?.handleInteractionAction(action)
        }
        transcript.onRunTerminalCommand = { [weak self] suggestion in
            if let handler = self?.onRunTerminalCommand {
                handler(suggestion)
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(suggestion.command, forType: .string)
            }
        }

        transcript.onReply = { [weak self] quote in
            self?.composer.beginReply(to: quote)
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
    }

    isolated deinit {
        loadTask?.cancel()
        replyTask?.cancel()
        stopTask?.cancel()
        for listener in providerListeners.values {
            listener.task.cancel()
        }
        for continuation in questionContinuations.values {
            continuation.resume(returning: .cancelled)
        }
        questionContinuations.removeAll()
        permissionBridge.cancelPending()
    }

    func respondToPermission(optionID: String?) {
        if let pending = permissionBridge.pendingRequest,
           let interactionID = interactionIDByRequest[pending.requestID] {
            resolvePermissionInteraction(
                interactionID: interactionID,
                optionID     : optionID
            )
            return
        }
        permissionBridge.respond(optionID: optionID)
    }

    /// Presents a multiple-choice question as a tailless agent-side bubble in the transcript and
    /// awaits the user's compiled answer or skip decision.
    func askQuestion(
        prompt                 : String,
        detail                 : String? = nil,
        options                : [AgentInteraction.ChoiceOption],
        allowsMultipleSelection: Bool = false,
        allowsOther            : Bool = true
    ) async -> AgentInteraction.Resolution {
        let interaction = AgentInteraction(
            kind: .question(
                prompt                 : prompt,
                detail                 : detail,
                options                : options,
                allowsMultipleSelection: allowsMultipleSelection,
                allowsOther            : allowsOther
            )
        )
        let targetConversation = conversationID
        interactionsByID[interaction.id] = interaction
        _ = await source.appendInteraction(
            interaction,
            in      : targetConversation,
            authorID: UUID()
        )
        transcript.refresh()
        onPermissionChange?(targetConversation, nil)
        return await withCheckedContinuation { continuation in
            questionContinuations[interaction.id] = continuation
        }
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
                timestamp: now.addingTimeInterval(-220)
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
                - [MetalBlurText.metal](file:///Users/developer/Projects/CoCo/CoCo/Components/MetalBlurText.metal) — reused for the final reply blur-morph sweep.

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
                        ACPPermissionOption(optionID: "deny", name: "Deny", kind: .rejectOnce),
                        ACPPermissionOption(optionID: "allow_once", name: "Allow Once", kind: .allowOnce),
                        ACPPermissionOption(optionID: "allow_always", name: "Allow Always", kind: .allowAlways),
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

    /// Replaces stored per-thread drafts and applies the active thread's draft if present.
    func restoreDrafts(_ drafts: [UUID: ThreadDraft]) {
        draftsByConversation = drafts
        if let active = drafts[conversationID] {
            composer.applyDraft(active)
        }
    }

    /// Returns `true` when `turn` is still the active turn owned by the currently visible conversation
    /// and the current task has not been cancelled.
    func owns(_ turn: ConversationTurn) -> Bool {
        activeTurn?.id == turn.id
            && conversationID == turn.conversationID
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
        conversationID       = nextID
        composer.isAnswering = false
        composer.applyDraft(drafts[nextID] ?? ThreadDraft())
        transcript.open(
            nextID,
            assistantName: assistantName
        )
    }

    /// Switches the active transcript and composer to another conversation ID, isolating drafts and
    /// safely cancelling any in-flight turn on the outgoing thread.
    func openConversation(_ nextID: UUID) {
        guard nextID != conversationID else { return }

        let outgoingID = conversationID
        draftsByConversation[outgoingID] = composer.captureDraft()

        loadTask?.cancel()
        let hadPendingStop = stopTask != nil
        stopTask?.cancel()
        stopTask = nil
        pendingReplacement = nil

        let detached = detachActiveTurn()
        cancelPendingInteractions(in: outgoingID)
        permissionBridge.cancelPending()

        if detached.wasActive || hadPendingStop {
            onTurnFinished?(outgoingID)
        }
        if let cancelledClient = detached.client,
           let sessionID = detached.turn?.sessionID {
            Task {
                try? await cancelledClient.cancel(sessionID: sessionID)
            }
        }

        conversationID       = nextID
        composer.isAnswering = false
        composer.applyDraft(draftsByConversation[nextID] ?? ThreadDraft())
        transcript.open(
            nextID,
            assistantName: assistantName
        )
        composer.requestFocus()
        onDraftsChanged?(draftsByConversation)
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
        startTurn(for: outgoing)
    }

    /// Steers the current draft into the active turn's subcard so it dispatches ahead of queued
    /// messages once the current response ends (or immediately via `sendSteeredNow()`).
    func steer() {
        guard composer.isAnswering else {
            sendOrQueue()
            return
        }
        _ = composer.steerCurrentDraft()
    }

    /// Interrupts the current response and immediately dispatches the shown steered draft.
    /// Leaves the item safely in the originating thread's steered queue if interrupted or switched.
    func sendSteeredNow() {
        guard let item = composer.shownSteeredItem() else { return }

        interruptAndStart(
            item     : item,
            isSteered: true
        )
    }

    /// Cancels the active response turn, notifies the captured ACP client, and records a stopped event.
    func stop() {
        guard composer.isAnswering || replyTask != nil || activeTurn != nil || pendingReplacement != nil else {
            return
        }

        let stoppedConversationID = conversationID
        pendingReplacement        = nil
        stopTask?.cancel()
        stopTask = nil

        let detached = detachActiveTurn()
        composer.isAnswering = false
        cancelPendingInteractions(in: stoppedConversationID)
        permissionBridge.cancelPending()

        stopTask = Task { [weak self] in
            if let cancelledClient = detached.client,
               let sessionID = detached.turn?.sessionID {
                try? await cancelledClient.cancel(sessionID: sessionID)
            }
            guard let self else { return }

            _ = await source.appendEvent(
                in     : stoppedConversationID,
                type   : .executionStopped,
                summary: "Stopped"
            )
            guard !Task.isCancelled else { return }

            self.stopTask = nil
            if self.conversationID == stoppedConversationID, self.activeTurn == nil {
                self.transcript.refresh()
            }
            self.onTurnFinished?(stoppedConversationID)
        }
    }

    /// Interrupts the current response and immediately dispatches the shown queued draft.
    /// Leaves the item safely in the originating thread's queue if interrupted or switched.
    func sendQueuedNow() {
        guard let item = composer.shownQueuedItem() else { return }

        interruptAndStart(
            item     : item,
            isSteered: false
        )
    }

    private func interruptAndStart(
        item     : QueuedDraft,
        isSteered: Bool
    ) {
        let stoppedConversationID = conversationID
        let hadRunningTurn        = composer.isAnswering || replyTask != nil || activeTurn != nil || stopTask != nil

        stopTask?.cancel()
        stopTask = nil
        let detached = detachActiveTurn()
        cancelPendingInteractions(in: stoppedConversationID)
        permissionBridge.cancelPending()

        guard hadRunningTurn else {
            pendingReplacement = nil
            guard let reserved = takePendingItem(id: item.id, isSteered: isSteered) else { return }

            startTurn(
                for      : reserved,
                isSteered: isSteered
            )
            return
        }

        let transitionID = UUID()
        pendingReplacement = PendingReplacement(
            id            : transitionID,
            conversationID: stoppedConversationID,
            itemID        : item.id,
            isSteered     : isSteered
        )

        stopTask = Task { [weak self] in
            if let cancelledClient = detached.client,
               let sessionID = detached.turn?.sessionID {
                try? await cancelledClient.cancel(sessionID: sessionID)
            }
            guard let self else { return }

            _ = await source.appendEvent(
                in     : stoppedConversationID,
                type   : .executionStopped,
                summary: "Stopped"
            )
            guard !Task.isCancelled,
                  self.conversationID == stoppedConversationID,
                  self.activeTurn == nil,
                  self.pendingReplacement?.id == transitionID else {
                return
            }

            self.stopTask           = nil
            self.pendingReplacement = nil
            self.transcript.refresh()

            guard let reserved = self.takePendingItem(id: item.id, isSteered: isSteered) else {
                self.composer.isAnswering = false
                self.onTurnFinished?(stoppedConversationID)
                return
            }
            self.startTurn(
                for      : reserved,
                isSteered: isSteered
            )
        }
    }

    private func takePendingItem(
        id       : UUID,
        isSteered: Bool
    ) -> QueuedDraft? {
        if isSteered {
            composer.removeSteered(id: id)
        } else {
            composer.removeQueued(id: id)
        }
    }

    private func detachActiveTurn() -> DetachedTurn {
        let previousTurn   = activeTurn
        let previousClient = activeClient
        let adapterKey     = previousTurn.flatMap { turn in
            turn.sessionID.map {
                SessionAdapterKey(
                    provider            : turn.provider,
                    sessionID           : $0,
                    connectionGeneration: turn.connectionGeneration
                )
            }
        }
        let wasActive = previousTurn != nil || replyTask != nil || composer.isAnswering

        replyTask?.cancel()
        replyTask    = nil
        activeTurn   = nil
        activeClient = nil
        if let adapterKey {
            adaptersByKey.removeValue(forKey: adapterKey)
        }
        return DetachedTurn(
            turn      : previousTurn,
            client    : previousClient,
            adapterKey: adapterKey,
            wasActive : wasActive
        )
    }

    /// Resolves pasted, dropped, or chosen attachment sources off the main actor and delivers them
    /// back to the originating conversation's draft.
    func attach(_ sources: [AttachmentSource]) {
        guard !sources.isEmpty else { return }

        let targetConversationID = conversationID
        Task { [weak self] in
            let resolved = await Task.detached(priority: .userInitiated) {
                sources.map(Self.makeAttachment(from:))
            }.value
            guard let self else { return }

            if self.conversationID == targetConversationID {
                self.composer.addAttachments(resolved)
            } else {
                var stored = self.draftsByConversation[targetConversationID] ?? ThreadDraft()
                stored.attachments.append(contentsOf: resolved)
                self.draftsByConversation[targetConversationID] = stored
                self.onDraftsChanged?(self.snapshotDrafts())
            }
        }
    }

    /// Opens the quoted message inside the transcript.
    func revealQuote(_ messageID: UUID) {
        transcript.revealQuoted(messageID)
    }

    private func startTurn(
        for outgoing: QueuedDraft,
        isSteered   : Bool = false
    ) {
        let activeConversationID = conversationID
        let requestedSelection   = outgoing.modelSelection ?? composer.modelSelection
        let provider             = requestedSelection.provider
        var turn = ConversationTurn(
            conversationID: activeConversationID,
            provider      : provider
        )
        activeTurn           = turn
        activeClient         = nil
        composer.isAnswering = true
        onTurnStarted?(activeConversationID)

        replyTask?.cancel()
        replyTask = Task { [weak self] in
            guard let self else { return }

            _ = await source.appendMessage(
                in         : activeConversationID,
                authorID   : nil,
                text       : outgoing.text,
                delivery   : .completed,
                quote      : outgoing.quote,
                attachments: outgoing.attachments,
                isSteered  : isSteered
            )
            guard self.owns(turn) else { return }
            self.transcript.refresh()

            let assistantID = UUID()
            var adapterKey: SessionAdapterKey?

            do {
                let rawWorkspaceURL = self.workingDirectoryProvider?(activeConversationID)
                let workspaceStatus = await Task.detached(priority: .userInitiated) {
                    WorkspaceStatus.evaluate(rawWorkspaceURL)
                }.value
                guard self.owns(turn) else { return }

                guard let workspaceStatus else {
                    throw ACPError.invalidResponse(
                        "Choose a project folder before sending a message. CoCo will not run agents in your home folder automatically."
                    )
                }
                guard case .available(let workspaceURL) = workspaceStatus else {
                    throw ACPError.invalidResponse(workspaceStatus.message)
                }
                let resolvedCWD = workspaceURL.standardizedFileURL.path

                let client = try await self.acpRegistry.connect(provider: provider)
                guard self.owns(turn) else { return }

                let generation = self.connectionGeneration(for: provider, client: client)
                turn = ConversationTurn(
                    id                  : turn.id,
                    conversationID      : turn.conversationID,
                    provider            : turn.provider,
                    connectionGeneration: generation,
                    sessionID           : nil
                )
                self.activeTurn   = turn
                self.activeClient = client
                self.ensureListener(for: provider, client: client, generation: generation)

                let profile = await self.acpRegistry.profile(for: provider)
                guard self.owns(turn) else { return }
                let resolvedProfilePath = profile?.executable

                let sessionID: String
                if let existing = self.sessionsByConversation[activeConversationID],
                   existing.provider == provider,
                   existing.cwd == resolvedCWD,
                   existing.profilePath == resolvedProfilePath,
                   existing.connectionGeneration == generation {
                    sessionID = existing.sessionID
                } else {
                    self.sessionsByConversation.removeValue(forKey: activeConversationID)
                    let projectID = self.projectIDProvider?(activeConversationID)
                    let mcpServers = await self.acpRegistry.effectiveMCPServers(
                        for      : provider,
                        projectID: projectID
                    )
                    guard self.owns(turn) else { return }

                    sessionID = try await client.newSession(
                        cwd       : resolvedCWD,
                        mcpServers: mcpServers
                    )
                    guard self.owns(turn) else { return }

                    self.sessionsByConversation[activeConversationID] = LiveSessionRecord(
                        provider            : provider,
                        sessionID           : sessionID,
                        connectionGeneration: generation,
                        cwd                 : resolvedCWD,
                        profilePath         : resolvedProfilePath,
                        profileID           : nil
                    )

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
                }
                guard self.owns(turn) else { return }

                // Reconcile advertised session options and apply the requested selection without
                // silently swapping models on rejection (`COCO-009`).
                let advertised = await client.sessionOptions(sessionID: sessionID)
                guard self.owns(turn) else { return }
                self.composer.applyLiveSessionOptions(advertised, for: provider)

                do {
                    try await client.configureSession(
                        sessionID: sessionID,
                        selection: requestedSelection
                    )
                    guard self.owns(turn) else { return }
                    self.composer.activeSessionSelection = requestedSelection
                } catch {
                    guard self.owns(turn) else { return }
                    self.composer.catalogueErrorByProvider[provider] = "Model option rejected: \(error.localizedDescription)"
                    throw error
                }

                turn.sessionID  = sessionID
                self.activeTurn = turn
                let resolvedKey = SessionAdapterKey(
                    provider            : provider,
                    sessionID           : sessionID,
                    connectionGeneration: generation
                )
                adapterKey = resolvedKey

                let adapter = ACPTurnAdapter(
                    store         : self.source,
                    conversationID: activeConversationID,
                    assistantID   : assistantID,
                    onRefresh     : { [weak self] in
                        guard let self, self.conversationID == activeConversationID else { return }
                        self.transcript.refresh()
                    }
                )
                self.adaptersByKey[resolvedKey] = adapter
                await adapter.beginTurn()
                guard self.owns(turn) else {
                    self.adaptersByKey.removeValue(forKey: resolvedKey)
                    return
                }

                let blocks = Self.promptBlocks(from: outgoing)
                _ = try await client.prompt(
                    sessionID: sessionID,
                    blocks   : blocks
                )
                guard self.owns(turn) else {
                    self.adaptersByKey.removeValue(forKey: resolvedKey)
                    return
                }

                await adapter.finishIfNeeded()
                guard self.owns(turn) else {
                    self.adaptersByKey.removeValue(forKey: resolvedKey)
                    return
                }

                if let remoteID = await client.remoteSessionID(for: sessionID),
                   !remoteID.isEmpty {
                    guard self.owns(turn) else {
                        self.adaptersByKey.removeValue(forKey: resolvedKey)
                        return
                    }
                    self.recordSessionBinding(
                        conversationID: activeConversationID,
                        provider      : provider,
                        remoteID      : remoteID,
                        profilePath   : resolvedProfilePath,
                        cwd           : resolvedCWD,
                        selection     : requestedSelection
                    )
                }

                guard self.owns(turn) else {
                    self.adaptersByKey.removeValue(forKey: resolvedKey)
                    return
                }

                self.adaptersByKey.removeValue(forKey: resolvedKey)
                let nextSteered = self.composer.takeFirstSteered()
                let nextQueued  = nextSteered == nil ? self.composer.takeFirstQueued() : nil

                self.activeTurn           = nil
                self.activeClient         = nil
                self.composer.isAnswering = false
                self.replyTask            = nil
                self.onTurnFinished?(activeConversationID)

                if let nextSteered {
                    self.startTurn(
                        for      : nextSteered,
                        isSteered: true
                    )
                } else if let nextQueued {
                    self.startTurn(for: nextQueued)
                }
            } catch {
                guard self.owns(turn) else {
                    if let adapterKey {
                        self.adaptersByKey.removeValue(forKey: adapterKey)
                    }
                    return
                }

                if let adapterKey {
                    self.adaptersByKey.removeValue(forKey: adapterKey)
                }
                let profile = await self.acpRegistry.profile(for: provider)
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
                self.activeTurn           = nil
                self.activeClient         = nil
                self.composer.isAnswering = false
                self.replyTask            = nil
                self.onTurnFailed?(activeConversationID)
            }
        }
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
        onSessionBindingsChanged?(snapshotSessionBindings())
    }

    private func connectionGeneration(
        for provider: ModelProvider,
        client      : any ACPClientProtocol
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

    private func handlePermissionBridgeChange(_ request: ACPPermissionRequest?) {
        if let request {
            let targetConversation = conversationID
            let activeProv         = activeTurn?.provider ?? composer.modelSelection.provider
            let projectPath        = workingDirectoryProvider?(targetConversation)?.path
            permissionConversation = targetConversation
            let toolTitle = request.toolCall?.title?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTitle = (toolTitle?.isEmpty == false ? toolTitle : nil) ?? "Permission requested"
            let interaction = AgentInteraction(
                kind: .permission(
                    requestID: request.requestID,
                    toolKind : request.toolCall?.kind,
                    toolTitle: resolvedTitle,
                    detail   : request.toolCall?.locations.first,
                    options  : request.options
                )
            )
            interactionsByID[interaction.id]          = interaction
            interactionIDByRequest[request.requestID] = interaction.id
            Task { [weak self] in
                guard let self else { return }

                // Check strictly scoped saved rules before prompting the user.
                if let matchedOptionID = await self.permissionPolicy.evaluate(
                    provider   : activeProv,
                    projectPath: projectPath,
                    request    : request
                ) {
                    _ = await self.source.appendInteraction(
                        interaction,
                        in      : targetConversation,
                        authorID: UUID()
                    )
                    if self.conversationID == targetConversation {
                        self.transcript.refresh()
                    }
                    self.resolvePermissionInteraction(
                        interactionID: interaction.id,
                        optionID     : matchedOptionID,
                        persistRule  : false
                    )
                    return
                }

                self.onPermissionChange?(targetConversation, request)
                _ = await self.source.appendInteraction(
                    interaction,
                    in      : targetConversation,
                    authorID: UUID()
                )
                if self.conversationID == targetConversation {
                    self.transcript.refresh()
                }
            }
        } else {
            let targetConversation = permissionConversation ?? conversationID
            permissionConversation = nil
            onPermissionChange?(targetConversation, nil)
        }
    }

    private func handleInteractionAction(_ action: AgentInteractionAction) {
        switch action {
        case .choosePermission(let interactionID, let optionID):
            resolvePermissionInteraction(
                interactionID: interactionID,
                optionID     : optionID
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
            }
        case .toggleCollapse(let interactionID):
            guard var existing = interactionsByID[interactionID], existing.isResolved else { return }

            existing.isCollapsed.toggle()
            interactionsByID[interactionID] = existing
            let targetConversation = conversationID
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

    private func resolvePermissionInteraction(
        interactionID: UUID,
        optionID     : String?,
        persistRule  : Bool = true
    ) {
        guard let existing = interactionsByID[interactionID],
              case .permission(let requestID, let toolKind, let toolTitle, _, let options) = existing.kind,
              existing.isPending else { return }

        let resolution: AgentInteraction.Resolution
        var ruleDecision: ACPPermissionRule.Decision?
        if let optionID {
            let matched = options.first(where: { $0.optionID == optionID })
            let label   = matched?.name ?? optionID
            if matched?.kind == .rejectOnce || matched?.kind == .rejectAlways {
                resolution = .denied(optionID: optionID, label: label)
                if matched?.kind == .rejectAlways { ruleDecision = .deny }
            } else {
                resolution = .approved(optionID: optionID, label: label)
                if matched?.kind == .allowAlways { ruleDecision = .allow }
            }
        } else {
            resolution = .cancelled
        }

        if persistRule,
           let ruleDecision,
           let projectPath = workingDirectoryProvider?(conversationID)?.path,
           !projectPath.isEmpty,
           !toolTitle.isEmpty {
            let provider = activeTurn?.provider ?? composer.modelSelection.provider
            let rule = ACPPermissionRule(
                provider   : provider,
                projectPath: projectPath,
                toolKind   : toolKind,
                matchTitle : toolTitle,
                decision   : ruleDecision
            )
            Task { [weak self] in
                await self?.permissionPolicy.recordRule(rule)
            }
        }

        applyInteractionResolution(
            resolution,
            to: existing
        )
        interactionIDByRequest.removeValue(forKey: requestID)
        if permissionBridge.pendingRequest?.requestID == requestID {
            permissionBridge.respond(optionID: optionID)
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

        let lookup = Dictionary(uniqueKeysWithValues: options.map { ($0.id, $0.label) })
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
    }

    private func applyInteractionResolution(
        _ resolution: AgentInteraction.Resolution,
        to existing : AgentInteraction
    ) {
        var updated         = existing
        updated.resolution  = resolution
        updated.resolvedAt  = Date()
        // Keep the compiled bubble visible until the user explicitly collapses it to a tool row.
        updated.isCollapsed = false
        interactionsByID[updated.id] = updated

        let targetConversation = conversationID
        Task { [weak self] in
            guard let self else { return }

            await self.source.updateInteraction(
                updated,
                in: targetConversation
            )
            self.transcript.interactionUpdated(updated)
        }
        if let continuation = questionContinuations.removeValue(forKey: updated.id) {
            continuation.resume(returning: resolution)
        }
    }

    private func cancelPendingInteractions(in conversationID: UUID) {
        let pending = interactionsByID.values.filter { $0.isPending && $0.isPermission }
        for existing in pending {
            var updated         = existing
            updated.resolution  = .cancelled
            updated.resolvedAt  = Date()
            updated.isCollapsed = false
            interactionsByID[updated.id] = updated
            Task { [weak self] in
                guard let self else { return }

                await self.source.updateInteraction(
                    updated,
                    in: conversationID
                )
                self.transcript.interactionUpdated(updated)
            }
        }
        interactionIDByRequest.removeAll()
    }

    private func ensureListener(
        for provider: ModelProvider,
        client      : any ACPClientProtocol,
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

                if let sessionID = Self.sessionID(of: update) {
                    let key = SessionAdapterKey(
                        provider            : provider,
                        sessionID           : sessionID,
                        connectionGeneration: generation
                    )
                    if let adapter = self.adaptersByKey[key] {
                        await adapter.consume(update)
                    }
                }
            }
            guard let self, self.providerListeners[provider]?.generation == generation else { return }
            self.providerListeners[provider] = nil
        }
        providerListeners[provider] = (generation, task)
    }

    private static func sessionID(of update: ACPSessionUpdate) -> String? {
        switch update {
        case .agentMessageChunk(let id, _),
             .agentThoughtChunk(let id, _),
             .toolCall(let id, _),
             .toolCallUpdate(let id, _),
             .plan(let id, _),
             .turnCompleted(let id, _):
            id
        case .permissionRequested, .connectionStateChanged:
            nil
        }
    }

    private static func promptBlocks(from outgoing: QueuedDraft) -> [ACPContentBlock] {
        var blocks: [ACPContentBlock] = []
        if !outgoing.text.isEmpty {
            blocks.append(.text(outgoing.text))
        }
        for attachment in outgoing.attachments {
            blocks.append(
                .resourceLink(
                    uri     : "attachment://\(attachment.file)",
                    name    : attachment.name,
                    mimeType: nil
                )
            )
        }
        return blocks
    }

    private static func formatError(
        _ error: any Error,
        profile: ACPAgentProfile?
    ) -> (detail: String, suggestions: [TerminalCommandSuggestion]) {
        switch error {
        case ACPError.rpcError(let code, let message) where code == -32000:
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
        case ACPError.executableNotFound(let name):
            return (
                "Could not find `\(name)` on PATH. Check your installation or configure an explicit path in Settings → Providers.",
                [
                    TerminalCommandSuggestion(
                        label  : "Locate",
                        command: "which \(name)",
                        note   : "Check whether \(name) is installed and reachable in your shell."
                    ),
                ]
            )
        case ACPError.timeout(let method):
            var chips: [TerminalCommandSuggestion] = []
            if let executable = profile?.executable {
                chips.append(
                    TerminalCommandSuggestion(
                        label  : "Check CLI",
                        command: "\(executable) --version",
                        note   : "Verify the CLI responds without hanging."
                    )
                )
            }
            return (
                "Timed out waiting for `\(method)`. The agent took too long to respond.",
                chips
            )
        case ACPError.transportFailed(let detail):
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
        return MessageAttachment(
            name     : fileName,
            kind     : kind,
            byteCount: byteCount,
            file     : "\(UUID().uuidString).\(kind.fileExtension)"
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
