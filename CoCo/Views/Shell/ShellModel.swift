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
    let git         : GitWorkspaceService
    /// The changes over the composer.
    let diffCard    = DiffCardModel()
    let toolbar     : ChatToolbarModel
    let detailsLink = InspectorLink()
    let terminals   : TerminalWorkspaceModel
    /// The project's files, and whether the window is for them or for the chat.
    let editor      = EditorWorkspace(files: EditorFileStore())
    let workspace   : any WorkspaceOpening

    /// Bring the main window and Settings on screen from outside any view. Set as the window first appears, and good
    /// after it is closed.
    @ObservationIgnored
    var openMainWindow    : (() -> Void)?
    @ObservationIgnored
    var openSettingsWindow: (() -> Void)?

    /// Whether `Details` are there. Read only by what follows it in a body of its own: in the window's, each opening
    /// would build the sidebar, the chat and the composer again.
    var showsDetails = false {
        didSet {
            guard showsDetails != oldValue else { return }

            detailsLink.isOpen = showsDetails
            if !showsDetails { areDetailsForBeside = false }
            // Over the files' chat it is already beside them.
            guard showsDetails, diffCard.isOpen, editor.mode == .chat else { return }

            // Beside a diff that is open they show the files it is of.
            showsBeside        = false
            selectedTerminalID = nil
            shownChanges.select(.changes)
        }
    }

    /// `Details` were opened only for what is beside the chat or the files, and go when it does.
    @ObservationIgnored
    var areDetailsForBeside = false

    /// The composer had the keyboard as a file was opened beside the chat, and gets it back.
    @ObservationIgnored
    var returnsToComposer = false

    /// The changes were on screen as one of them was opened over the chat beside the files, and are again after it.
    @ObservationIgnored
    var returnsToChanges = false

    #if DEBUG
    /// The Debug menu opened `Details` for its sample, and they go when it does.
    @ObservationIgnored
    var hasSampleDetails = false
    #endif

    /// The history is read: what is on screen may be saved from now on.
    private(set) var isRestored = false

    let source: InMemoryConversationSource

    /// The agents of this Mac as they were last looked for; nil until then.
    @ObservationIgnored
    var agents: [ModelProvider: ProviderAgent]?

    /// Those whose last turn failed for want of a sign-in. Forgotten at the next launch.
    @ObservationIgnored
    var signedOutProviders: Set<ModelProvider> = []

    @ObservationIgnored
    var providerRefresh: Task<Void, Never>?

    /// The one chat that is not in the sidebar yet. It keeps its ID, and so its draft, until its first message.
    @ObservationIgnored
    private var newChatID: UUID

    @ObservationIgnored
    private var restoration: Task<Void, Never>?

    @ObservationIgnored
    private lazy var saver = SaveScheduler { [weak self] in
        await self?.save()
    }

    init(
        services : AppServices,
        workspace: (any WorkspaceOpening)? = nil
    ) {
        let workspace      = workspace ?? SystemWorkspaceOpening()
        let isPreview      = services.conversationStore.storageURL == nil
        let conversationID = UUID()
        let git            = GitWorkspaceService()
        self.services     = services
        self.workspace    = workspace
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
            workspace       : workspace,
            acpRegistry     : services.acpRegistry,
            permissionBridge: services.permissionBridge,
            permissionPolicy: services.permissionPolicy,
            attachmentStore : services.attachmentStore
        )
        self.onboarding   = OnboardingViewModel(services: services)
        self.changes      = GitChangesViewModel(service: git)
        self.git          = git
        self.toolbar      = ChatToolbarModel(service: git)
        self.terminals    = TerminalWorkspaceModel(registry: services.terminals)

        conversation.takePermissionRequests()
        conversation.transcript.usesExternalScrollPill = true
        conversation.transcript.gitHistory             = { try? await git.history(at: $0) }
        conversation.transcript.onShowChanges          = { [weak changes, weak diffCard] words in
            changes?.selectComparison(.uncommitted)
            diffCard?.toggle(from: words)
        }
        conversation.onRunTerminalCommand = { [weak self] suggestion in
            self?.runTerminalCommand(suggestion)
        }
        conversation.transcript.onOpenFile = { [weak self] file, line, column in
            self?.openLink(to: file, line: line, column: column) ?? false
        }
        editor.activeAgent = { [weak self] in self?.agent(in: $0) }
        editor.comments    = conversation.comments
        // Beside the chats, so what is not to be kept of those is not kept of these.
        editor.recentFiles = RecentFilesStore(
            fileURL: services.conversationStore.storageURL?.deletingLastPathComponent().appending(path: "recent-files.json")
        )
        conversation.comments.onShow = { [weak self] in self?.show($0) }
        wireSidebar()
        followProviders()
    }

    private func wireSidebar() {
        services.onRemoveProject = { [weak self] id in
            self?.deleteProject(id)
        }
        sidebar.onRemoveProject = { [weak services] id in
            services?.removeProject(id)
        }
        sidebar.onRevealFolder = { [workspace] folder in
            workspace.reveal(folder)
        }
        conversation.workingDirectoryProvider = { [weak sidebar] id in
            sidebar?.project(ofChat: id)?.folderURL
        }
        conversation.projectIDProvider = { [weak sidebar] id in
            sidebar?.project(ofChat: id)?.id
        }
        conversation.isNewChat = { [weak self] id in
            id == self?.newChatID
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
        conversation.onTurnStarted = { [weak sidebar, weak editor] id, provider in
            sidebar?.updateStatus(
                .working,
                for     : id,
                provider: provider
            )
            // The agent is to read what the person sees.
            Task { await editor?.save() }
        }
        conversation.onTurnFinished = { [weak sidebar] id in
            sidebar?.updateStatus(
                .finished,
                for: id
            )
        }
        conversation.onAnswered = { [weak self] id in
            self?.sidebar.noteReply(in: id)
            self?.noteAnswer(in: id)
        }
        conversation.onTurnFailed = { [weak self] failure in
            self?.sidebar.updateStatus(
                .error,
                for: failure.conversationID
            )
            self?.noteFailure(failure)
        }
        conversation.onTurnMeasured = { [weak services] turn, measure in
            services?.recordTurn(turn, measure)
        }
        conversation.onLimitsUpdated = { [weak services] provider, limits in
            services?.noteLimits(limits, of: provider)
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

    /// Whether the Debug menu's sample is in the place of the open chat.
    var showsSample: Bool {
        #if DEBUG
        services.debugPreview.showcase != nil
        #else
        false
        #endif
    }

    /// The chat on screen: the open one, or the Debug menu's sample in its place.
    var shownConversation: ConversationViewModel {
        #if DEBUG
        services.debugPreview.showcase ?? conversation
        #else
        conversation
        #endif
    }

    /// The project of the open chat, or the one a new chat is to be in.
    var activeProject: SidebarProject? {
        sidebar.selectedContext?.project ?? sidebar.draftProject
    }

    /// The changes on screen: the project's, or the sample's own.
    var shownChanges: GitChangesViewModel {
        #if DEBUG
        services.debugPreview.workspace?.changes ?? changes
        #else
        changes
        #endif
    }

    // MARK: Chats

    /// Opens a new chat, or goes back to the one that was left before its first message.
    func startNewThread() {
        let isResuming = conversation.draft(for: newChatID)?.hasContent == true
        sidebar.beginNewThread(resuming: isResuming)
        conversation.openConversation(newChatID)
        focusComposer()
        // What is being written keeps the model it was written for.
        if !isResuming {
            applyPreferredProvider()
            leaveDisabledProvider()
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
        cleanupTerminals(for: id)
        sidebar.removeThread(id)
        Task {
            await source.removeConversation(id)
        }
    }

    /// Stops and forgets every chat of the project as `deleteThread` does, then the project itself.
    func deleteProject(_ id: UUID) {
        guard let project = sidebar.projects.first(where: { $0.id == id }) else { return }

        for thread in project.threads {
            deleteThread(thread.id)
        }
        sidebar.projects.removeAll { $0.id == id }
        sidebar.expandedProjectIDs.remove(id)
        if sidebar.draftProjectID == id {
            sidebar.draftProjectID = sidebar.projects.first?.id
        }
        sidebar.onStateChanged?()
    }

    /// Selects a project's preferred provider for the next session; a running chat is left alone.
    func applyPreferredProvider() {
        let composer = conversation.composer
        guard sidebar.selectedThreadID == nil,
              let projectID = sidebar.draftProjectID,
              let provider = services.projectOverrides[projectID]?.preferredProvider,
              !services.appPreferences.disabledProviders.contains(provider),
              composer.modelSelection.provider != provider else { return }

        choose(provider)
    }

    /// Has a chat not begun yet start with an agent that is on, once it is known which are here. One that began, or that
    /// something is written for, keeps what it has.
    func leaveDisabledProvider() {
        let composer = conversation.composer
        guard agents != nil, sidebar.selectedThreadID == nil, conversation.draft(for: conversation.conversationID)?.hasContent != true,
              services.appPreferences.disabledProviders.contains(composer.modelSelection.provider),
              let provider = composer.offeredProviders.first else { return }

        choose(provider)
    }

    /// Selects `provider`, as it is before anybody chooses a model: the composer finds the one to begin with.
    private func choose(_ provider: ModelProvider) {
        conversation.composer.selectModel(ModelSelection(provider: provider, model: ""))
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
        leaveDisabledProvider()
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
        sidebar.projects.contains(where: Self.hasRunningTurn)
    }

    private static func hasRunningTurn(in project: SidebarProject) -> Bool {
        project.threads.contains { $0.status == .working || $0.status == .waiting }
    }

    /// Whether an agent works in `folder`, or waits for an answer there, or a terminal runs in it.
    func isInUse(_ folder: URL) -> Bool {
        let path = folder.resolvingSymlinksInPath().path
        func isInside(_ place: URL?) -> Bool {
            guard let place = place?.resolvingSymlinksInPath().path else { return false }

            return place == path || place.hasPrefix(path + "/")
        }
        return sidebar.projects.contains { Self.hasRunningTurn(in: $0) && isInside($0.folderURL) }
            // Where it was started, and where its shell went.
            || terminals.runningSessions().contains { isInside($0.scope.workspaceURL) || isInside($0.cwd) }
    }

    /// Saves everything as it is, half an answer included, then ends the agents, which outlive the app otherwise.
    func prepareToQuit() async {
        await saver.saveNow()
        await services.finishWrites()
        await services.acpRegistry.disconnectAll()
    }
}
#endif
