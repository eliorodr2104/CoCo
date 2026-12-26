#if os(macOS)
import Foundation
import Observation

/// What the main window shows and everything it saves, built once for the whole app.
///
/// The window only looks at it. Closing the window leaves the turns running and their answers saved, and opening it
/// again finds the same chat, instead of a second model on the same history.
@Observable
@MainActor
final class ShellModel {

    let services    : AppServices
    let sidebar     : SidebarViewModel
    let conversation: ConversationViewModel
    let onboarding  : OnboardingViewModel
    let changes     : GitChangesViewModel
    /// The changes over the composer.
    let diffCard    = DiffCardModel()
    let toolbar     : ChatToolbarModel

    /// The history is read: what is on screen may be saved from now on.
    private(set) var isRestored = false

    private let source: InMemoryConversationSource

    /// The one chat that is not in the sidebar yet. It keeps its ID, and so its draft, until its first message.
    @ObservationIgnored
    private var newChatID: UUID

    @ObservationIgnored
    private var restoration: Task<Void, Never>?

    @ObservationIgnored
    private var lastCLIProxyCLISignature: String?

    @ObservationIgnored
    private lazy var saver = SaveScheduler { [weak self] in
        await self?.save()
    }

    init(services: AppServices) {
        let isPreview      = services.conversationStore.storageURL == nil
        let conversationID = UUID()
        let git            = GitWorkspaceService()
        self.services     = services
        self.newChatID    = conversationID
        let sidebar        = SidebarViewModel(
            projects: isPreview
                ? SidebarViewModel.makeSampleProjects(primaryThreadID: conversationID)
                : []
        )
        self.sidebar      = sidebar
        self.source       = InMemoryConversationSource(
            onMessage: { [weak sidebar] id, date in
                Task { @MainActor [weak sidebar] in
                    sidebar?.recordMessage(in: id, at: date)
                }
            }
        )
        self.conversation = ConversationViewModel(
            conversationID  : conversationID,
            assistantName   : "CoCo",
            source          : source,
            workspace       : SystemWorkspaceOpening(),
            acpRegistry     : services.acpRegistry,
            permissionBridge: services.permissionBridge,
            permissionPolicy: services.permissionPolicy,
            attachmentStore : services.attachmentStore
        )
        self.onboarding   = OnboardingViewModel(services: services)
        self.changes      = GitChangesViewModel(service: git)
        self.toolbar      = ChatToolbarModel(service: git)

        conversation.takePermissionRequests()
        conversation.transcript.usesExternalScrollPill = true
        conversation.transcript.gitHistory             = { try? await git.history(at: $0) }
        conversation.transcript.onShowChanges          = { [weak changes, weak diffCard] words in
            changes?.selectComparison(.uncommitted)
            diffCard?.toggle(from: words)
        }
        wireSidebar()
    }

    private func wireSidebar() {
        conversation.workingDirectoryProvider = { [weak sidebar] id in
            sidebar?.project(ofChat: id)?.folderURL
        }
        conversation.projectIDProvider = { [weak sidebar] id in
            sidebar?.project(ofChat: id)?.id
        }
        conversation.onFirstMessage = { [weak self] id, text in
            guard let self else { return }

            if id == newChatID {
                newChatID = UUID()
            }
            sidebar.createThread(
                id   : id,
                in   : sidebar.draftProjectID,
                title: text
            )
        }
        conversation.onForked = { [weak sidebar] origin, copy in
            sidebar?.fileFork(
                copy,
                of: origin
            )
        }
        conversation.onTurnStarted = { [weak sidebar] id, provider in
            sidebar?.updateStatus(
                .working,
                for     : id,
                provider: provider
            )
        }
        conversation.onTurnFinished = { [weak sidebar] id in
            sidebar?.updateStatus(
                .finished,
                for: id
            )
        }
        conversation.onAnswered = { [weak sidebar] id in
            sidebar?.noteReply(in: id)
        }
        conversation.onTurnFailed = { [weak sidebar] id in
            sidebar?.updateStatus(
                .error,
                for: id
            )
        }
        conversation.onTurnMeasured = { [weak services] turn, measure in
            services?.recordTurn(turn, measure)
        }
        conversation.onLimitsUpdated = { [weak services] provider, limits in
            services?.noteLimits(limits, of: provider)
        }
        conversation.onModelsDiscovered = { [weak services] provider, models in
            services?.noteDiscoveredModels(models, for: provider)
        }
        conversation.onAwaitingChange = { [weak sidebar, weak conversation] id, isAwaiting in
            if isAwaiting {
                sidebar?.updateStatus(
                    .waiting,
                    for: id
                )
            } else if conversation?.isAnswering(in: id) == true {
                sidebar?.updateStatus(
                    .working,
                    for: id
                )
            }
        }
    }

    // MARK: Chats

    /// Opens a new chat, or goes back to the one that was left before its first message.
    func startNewThread() {
        let isResuming = conversation.draft(for: newChatID)?.hasContent == true
        sidebar.beginNewThread(resuming: isResuming)
        conversation.openConversation(newChatID)
        conversation.composer.requestFocus()
        // What is being written keeps the model it was written for.
        if !isResuming {
            applyPreferredProvider()
        }
    }

    /// Shows the chat selected in the sidebar.
    func openSelectedThread() {
        guard isRestored, let selectedID = sidebar.selectedThreadID else { return }

        conversation.openConversation(selectedID)
    }

    /// Stops what the thread is doing and forgets it, on disk too. The one on screen gives way to a new chat first,
    /// so its composer is not saved as a draft of it.
    func deleteThread(_ id: UUID) {
        if sidebar.selectedThreadID == id {
            startNewThread()
        }
        conversation.discardConversation(id)
        sidebar.removeThread(id)
        Task {
            await source.removeConversation(id)
        }
    }

    /// Offers the API profiles that are in use, with the models their servers listed.
    func offerAPIProfiles() {
        let composer = conversation.composer

        if let cliProxy = services.cliProxyStore {
            let cfg = cliProxy.configuration
            let nextSig = "\(cfg.isEnabled)|\(cfg.baseURLString)|\(cfg.keyOrigin ?? "")|\(cfg.effectiveExportEnvKeyToCLIs)"
            if lastCLIProxyCLISignature != nil, lastCLIProxyCLISignature != nextSig {
                conversation.invalidateModelDiscovery(for: [.codex, .claudeCode])
            }
            lastCLIProxyCLISignature = nextSig
        } else {
            lastCLIProxyCLISignature = nil
        }

        for profile in services.apiProfiles {
            composer.catalogues[profile.kind.provider] = profile.configuration.offeredModels
        }

        if let cliProxy = services.cliProxyStore,
           cliProxy.configuration.isInUse,
           cliProxy.configuration.effectiveExportEnvKeyToCLIs {
            let ids = (cliProxy.configuration.modelIDs ?? [])
                + (cliProxy.limitsState.snapshot?.accounts.flatMap { $0.routedModels ?? [] } ?? [])
            var seen = Set<String>()
            let uniqueIDs = ids.filter { seen.insert($0).inserted }
            for target in [ModelProvider.codex, .claudeCode] {
                let matching = uniqueIDs.filter {
                    !$0.isEmpty && ModelInfo.maker(of: $0) == target
                }
                if !matching.isEmpty,
                   composer.liveOptionsByProvider[target]?.availableModels.isEmpty ?? true {
                    composer.catalogues[target] = matching.map {
                        ModelInfo(
                            id: $0,
                            efforts: ModelSelection.supportedEfforts(provider: target, model: $0)
                        )
                    }
                }
            }
        }

        var disabledModels: [ModelProvider: Set<String>] = [:]
        for provider in ModelProvider.allCases {
            let disabled = services.appPreferences.modelVisibility.disabledModelIDs(for: provider)
            if !disabled.isEmpty {
                disabledModels[provider] = disabled
            }
        }
        composer.disabledModelsByProvider = disabledModels

        composer.offeredProviders = ModelProvider.allCases.filter { provider in
            guard services.isProviderEnabled(provider) else { return false }
            if let kind = APIProfileKind(provider: provider),
               let store = services.apiProfiles.first(where: { $0.kind == kind }) {
                return store.configuration.isOfferedInPicker
            }
            return true
        }

        for profile in services.apiProfiles {
            guard composer.modelSelection.provider == profile.kind.provider,
                  composer.modelSelection.model.isEmpty,
                  let firstModel = composer.effectiveCatalogues[profile.kind.provider]?.first(where: { !$0.id.isEmpty }) else {
                continue
            }
            var upgraded = composer.modelSelection
            upgraded.model = firstModel.id
            composer.selectModel(upgraded)
        }

        if conversation.transcript.isEmpty && !composer.isAnswering {
            if !composer.offeredProviders.contains(composer.modelSelection.provider),
               let fallbackProvider = composer.offeredProviders.first {
                let firstModel = composer.effectiveCatalogues[fallbackProvider]?.first(where: { !$0.id.isEmpty })
                    ?? composer.effectiveCatalogues[fallbackProvider]?.first
                composer.selectModel(
                    ModelSelection(
                        provider: fallbackProvider,
                        model: firstModel?.id ?? fallbackProvider.defaultModels.first ?? "",
                        effort: firstModel?.startingEffort ?? .medium
                    )
                )
            } else if !composer.modelSelection.model.isEmpty,
                      !services.isModelEnabled(composer.modelSelection.model, for: composer.modelSelection.provider) {
                let replacement = composer.effectiveCatalogues[composer.modelSelection.provider]?.first(where: { !$0.id.isEmpty })
                composer.selectModel(
                    ModelSelection(
                        provider: composer.modelSelection.provider,
                        model: replacement?.id ?? "",
                        effort: replacement?.startingEffort ?? composer.modelSelection.effort,
                        permissionMode: composer.modelSelection.permissionMode
                    )
                )
            }
        }
    }

    /// Selects a project's preferred provider for the next session; a running chat is left alone.
    func applyPreferredProvider() {
        let composer = conversation.composer
        guard sidebar.selectedThreadID == nil,
              let projectID = sidebar.draftProjectID,
              let provider = services.projectOverrides[projectID]?.preferredProvider,
              composer.modelSelection.provider != provider else { return }

        guard composer.offeredProviders.contains(provider) else { return }
        let info = composer.effectiveCatalogues[provider]?.first
        guard let model = info?.id ?? provider.defaultModels.first else { return }

        composer.selectModel(
            ModelSelection(
                provider: provider,
                model   : model,
                effort  : info?.startingEffort ?? .medium
            )
        )
    }

    // MARK: History

    /// Reads the saved history once, however many windows ask for it.
    func restore() async {
        if restoration == nil {
            restoration = Task { await readHistory() }
        }
        await restoration?.value
    }

    private func readHistory() async {
        let store = services.conversationStore
        guard store.storageURL != nil else {
            conversation.loadSampleConversation()
            isRestored = true
            return
        }

        var snapshot      = PersistedConversationSnapshot.empty
        var isFromHistory = false
        if await store.hasPersistedFile() {
            let loaded = await store.load()
            snapshot   = loaded.snapshot
            services.didRecoverConversationsFromFile = loaded.didRecoverFromMalformed
            services.conversationPersistenceError    = await store.blockedReason()
            isFromHistory = !loaded.didRecoverFromMalformed && services.conversationPersistenceError == nil
        }
        // An unreadable history may still be recovered by hand, with the images its messages mention.
        let hasUnreadableCopy = await store.hasUnreadableCopy()
        conversation.prunesAttachments = isFromHistory && !hasUnreadableCopy

        if isFromHistory {
            snapshot.markInterruptedWork()
            await source.restoreState(
                messages: snapshot.messagesByConversation,
                events  : snapshot.eventsByConversation
            )
            sidebar.restore(from: snapshot)
            conversation.restoreSessionBindings(snapshot.sessionBindings)
            if let saved = snapshot.newThreadID, sidebar.project(holding: saved) == nil {
                newChatID = saved
            }
        }
        // Also with nothing to restore: a transcript that was never opened shows no message sent in it.
        conversation.restoreInitialConversation(
            sidebar.selectedThreadID ?? newChatID,
            drafts: isFromHistory ? snapshot.typedDrafts : conversation.snapshotDrafts()
        )
        isRestored = true
        await followChanges()
    }

    private func followChanges() async {
        let noteChange: () -> Void = { [weak self] in
            self?.saver.noteChange()
        }
        sidebar.onStateChanged                = noteChange
        conversation.onDraftsChanged          = noteChange
        conversation.onSessionBindingsChanged = noteChange
        await source.setOnMutation { [saver] in
            Task { @MainActor in
                saver.noteChange()
            }
        }
    }

    private func save() async {
        // Until the history is read, what is here would take its place.
        guard isRestored, services.conversationStore.storageURL != nil else { return }

        let timeline     = await source.exportState()
        let sidebarParts = sidebar.exportSnapshotParts()
        let isNewChat    = sidebarParts.selectedThreadID == nil
        // ponytail: the whole history is written each time, off the main actor; one file per chat when it weighs.
        let snapshot     = await Self.snapshot(
            PersistedConversationSnapshot(
                projects          : sidebarParts.projects,
                threads           : sidebarParts.threads,
                sessionBindings   : conversation.snapshotSessionBindings(),
                selectedThreadID  : sidebarParts.selectedThreadID,
                draftProjectID    : sidebarParts.draftProjectID,
                newThreadID       : newChatID,
                newThreadProjectID: isNewChat ? sidebarParts.draftProjectID : sidebar.newChatProjectID,
                drafts            : conversation.snapshotDrafts()
            ),
            messages: timeline.messages,
            events  : timeline.events
        )
        do {
            try await services.conversationStore.save(snapshot)
            if services.conversationPersistenceError != nil {
                services.conversationPersistenceError = nil
            }
        } catch {
            services.conversationPersistenceError = error.localizedDescription
        }
    }

    /// Adds every message and event to `state`, away from the main actor: they grow with the whole history.
    @concurrent
    private nonisolated static func snapshot(
        _ state : PersistedConversationSnapshot,
        messages: [UUID: [MessageSnapshot]],
        events  : [UUID: [ConversationEvent]]
    ) async -> PersistedConversationSnapshot {
        var snapshot = state
        snapshot.messages = PersistedConversationSnapshot.flattenMessages(messages)
        snapshot.events   = PersistedConversationSnapshot.flattenEvents(events)
        return snapshot
    }

    /// Whether an agent works, or waits for an answer, in any chat.
    var hasRunningTurn: Bool {
        sidebar.projects.contains { project in
            project.threads.contains { $0.status == .working || $0.status == .waiting }
        }
    }

    /// Saves everything as it is, half an answer included, then ends the agents, which outlive the app otherwise.
    func prepareToQuit() async {
        services.cliProxyStore?.stopLimitsPolling()
        await saver.saveNow()
        await services.finishWrites()
        await services.acpRegistry.disconnectAll()
    }
}
#endif
