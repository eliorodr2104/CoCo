//
//  ShellView.swift
//  CoCo
//
//  Created by Eliomar on 20/12/2026.
//

import SwiftUI
import UniformTypeIdentifiers

struct ShellView: View {

    @State
    private var sidebar: SidebarViewModel

    #if os(macOS)
    @State
    private var conversation: ConversationViewModel

    @State
    private var onboarding: OnboardingViewModel

    @State
    private var services: AppServices

    @State
    private var conversationSource: InMemoryConversationSource

    @State
    private var gitInspector: GitChangesViewModel

    @State
    private var toolbar: ChatToolbarModel

    @State
    private var isInspectorPresented: Bool = false

    /// The changes over the composer.
    @State
    private var diffCard: DiffCardModel

    /// Goes up whenever the project's files may have changed: a turn ended, the app is in front again.
    @State
    private var projectRevision: Int = 0

    @State
    private var isFolderImporterVisible: Bool = false

    @State
    private var relocatingProjectID: UUID? = nil

    @State
    private var dismissedMissingProjectIDs: Set<UUID> = []

    @State
    private var departure = OnboardingDepartureTransition()

    /// Onboarding is over and saved, and stays on screen until the workspace can take its place.
    @State
    private var isLeavingOnboarding: Bool = false

    @State
    private var hasCompletedInitialRestore: Bool = false

    /// The usage under the toolbar's ring.
    @State
    private var showsUsage: Bool = false

    #if DEBUG
    /// The Debug menu opened `Details`, which go when the sample does.
    @State
    private var hasSampleDetails: Bool = false
    #endif

    @Environment(\.openSettings)
    private var openSettings

    private let workspace = SystemWorkspaceOpening()

    init(services: AppServices? = nil) {
        let resolvedServices = services ?? AppServices()
        let isPreview        = resolvedServices.conversationStore.storageURL == nil
        let conversationID   = UUID()
        let source           = InMemoryConversationSource()
        let sidebar          = SidebarViewModel(
            projects: isPreview
                ? SidebarViewModel.makeSampleProjects(primaryThreadID: conversationID)
                : []
        )
        let conversation = ConversationViewModel(
            conversationID  : conversationID,
            assistantName   : "CoCo",
            source          : source,
            workspace       : workspace,
            acpRegistry     : resolvedServices.acpRegistry,
            permissionBridge: resolvedServices.permissionBridge,
            permissionPolicy: resolvedServices.permissionPolicy,
            attachmentStore : resolvedServices.attachmentStore
        )
        conversation.transcript.usesExternalScrollPill = true
        conversation.workingDirectoryProvider = { [weak sidebar] id in
            guard let sidebar else { return nil }

            if let owner = sidebar.projects.first(where: { $0.threads.contains(where: { $0.id == id }) }) {
                return owner.folderURL
            }
            return sidebar.draftProject?.folderURL
        }
        let git = GitWorkspaceService()
        conversation.transcript.gitHistory = { try? await git.history(at: $0) }
        conversation.projectIDProvider = { [weak sidebar] id in
            guard let sidebar else { return nil }

            if let owner = sidebar.projects.first(where: { $0.threads.contains(where: { $0.id == id }) }) {
                return owner.id
            }
            return sidebar.draftProject?.id
        }
        conversation.onFirstMessage = { [weak sidebar] id, text in
            guard let sidebar else { return }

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
        conversation.onTurnStarted = { [weak sidebar] id in
            sidebar?.updateStatus(
                .working,
                for: id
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
        conversation.onTurnMeasured = { [weak resolvedServices] turn, measure in
            resolvedServices?.recordTurn(turn, measure)
        }
        conversation.onPermissionChange = { [weak sidebar, weak conversation] id, request in
            if request != nil {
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
        let changes  = GitChangesViewModel(service: git)
        let diffCard = DiffCardModel()
        conversation.transcript.onShowChanges = { [weak changes, weak diffCard] words in
            changes?.selectComparison(.uncommitted)
            diffCard?.toggle(from: words)
        }
        _gitInspector       = State(initialValue: changes)
        _diffCard           = State(initialValue: diffCard)
        _toolbar            = State(initialValue: ChatToolbarModel(service: git))
        _conversation       = State(initialValue: conversation)
        _conversationSource = State(initialValue: source)
        _onboarding         = State(initialValue: OnboardingViewModel(services: resolvedServices))
        _services           = State(initialValue: resolvedServices)
        _sidebar            = State(initialValue: sidebar)
    }
    #else
    init() {
        _sidebar = State(initialValue: SidebarViewModel())
    }
    #endif

    var body: some View {
        #if os(macOS)
        Group {
            if showsOnboarding {
                OnboardingView(viewModel: onboarding) { workspaceURL in
                    guard !isLeavingOnboarding else { return }

                    if let workspaceURL {
                        let project = sidebar.addProject(from: workspaceURL)
                        sidebar.draftProjectID = project.id
                    }
                    isLeavingOnboarding = true
                    departure.run {
                        services.isOnboardingPresented = false
                        isLeavingOnboarding = false
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
                .task {
                    // Past the light's own arrival, which it must not cost a frame.
                    try? await Task.sleep(for: .seconds(2))
                    await departure.prepare()
                }
            } else {
                mainSplitView
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showsOnboarding)
        .departureMark(departure.marks.window)
        .environment(\.departureMarks, departure.marks)
        .environment(\.cocoTheme, services.activeTheme)
        .environment(
            \.editorTypography,
            EditorTypography(
                family     : services.activeEditorFontFamily,
                size       : services.activeEditorFontSize,
                lineSpacing: services.activeEditorLineSpacingPts
            )
        )
        .tint(Color(services.activeTheme.accentColorName))
        .onChange(of: services.isOnboardingPresented) { _, isPresented in
            if isPresented {
                onboarding.phase = .switcher
            }
        }
        .onChange(of: onboarding.appearanceChoice) { _, newValue in
            services.appearanceChoice = newValue
            services.applyAppearance()
        }
        .onChange(of: onboarding.selectedTheme) {
            syncPreferencesToServices()
        }
        .onChange(of: onboarding.editorFontFamily) {
            syncPreferencesToServices()
        }
        .onChange(of: onboarding.editorFontSize) {
            syncPreferencesToServices()
        }
        .onChange(of: onboarding.editorLineSpacing) {
            syncPreferencesToServices()
        }
        .onChange(of: onboarding.defaultPermissionMode) {
            syncPreferencesToServices()
        }
        .task {
            await restoreConversations()
        }
        .onAppear {
            services.knownProjects = sidebar.projects
            services.applyAppearance()
        }
        #else
        mainSplitView
        #endif
    }

    private var mainSplitView: some View {
        NavigationSplitView {
            #if os(macOS)
            SidebarView(
                viewModel     : sidebar,
                onNewChat     : startNewThread,
                onDeleteThread: deleteThread
            )
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(
                min  : 200,
                ideal: 240,
                max  : 360
            )
            #else
            SidebarView(viewModel: sidebar)
                .navigationSplitViewColumnWidth(
                    min  : 200,
                    ideal: 240,
                    max  : 360
                )
            #endif
        } detail: {
            #if os(macOS)
            conversationPane
                .navigationTitle(sidebar.windowTitle)
                .toolbar(removing: .title)
                .toolbar {
                    if let heading {
                        ToolbarItem(placement: .navigation) {
                            ChatTitle(
                                title         : heading.title,
                                project       : heading.project,
                                git           : heading.git,
                                width         : toolbar.titleWidth,
                                onRename      : heading.onRename,
                                onChooseFolder: heading.onChooseFolder,
                                onOpenGit     : { words in
                                    shownChanges.selectComparison(.uncommitted)
                                    diffCard.toggle(from: words)
                                }
                            )
                            // A name half written belongs to its own chat.
                            .id(heading.id)
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }

                    ToolbarSpacer(.flexible)

                    ToolbarItemGroup(placement: .primaryAction) {
                        contextButton

                        Button("Details", systemImage: "sidebar.trailing") {
                            isInspectorPresented.toggle()
                        }
                        .help(isInspectorPresented ? "Hide the details" : "Show what changed in the project")
                    }
                }
                .inspector(isPresented: $isInspectorPresented) {
                    ChatInspector(
                        changes : shownChanges,
                        pieces  : shownConversation.pieces,
                        onShow  : { words in
                            // Open already, it shows the file that was pressed.
                            if !diffCard.isOpen { diffCard.open(from: words) }
                        },
                        onOpen  : { workspace.open($0) },
                        onReveal: { workspace.reveal($0) },
                        onChooseFolder: activeProject.map { project in { chooseFolder(for: project.id) } }
                    )
                    .inspectorColumnWidth(
                        min  : 280,
                        ideal: ChatInspector.width,
                        max  : 520
                    )
                }
                .onChange(of: showsChanges) {
                    if showsChanges {
                        refreshGitInspector()
                    } else {
                        gitInspector.cancel()
                    }
                }
                .onChange(of: toolbar.git, initial: true) {
                    conversation.transcript.uncommitted = toolbar.git
                }
                .onChange(of: conversation.composer.isAnswering) { _, isAnswering in
                    if !isAnswering { projectRevision += 1 }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    projectRevision += 1
                }
                .task(id: projectState) {
                    if showsChanges {
                        refreshGitInspector()
                    }
                    await toolbar.refresh(activeProjectFolderURL)
                }
                .navigationSplitViewColumnWidth(
                    min  : 320,
                    ideal: 640
                )
            #else
            Text("CoCo")
                .navigationTitle(sidebar.windowTitle)
            #endif
        }
        .navigationTitle(sidebar.windowTitle)
        #if os(macOS)
        // Over the chat, its details and the composer, which a piece goes between.
        .overlay {
            PieceFlightView(flight: shownConversation.pieces)
                .id(ObjectIdentifier(shownConversation))
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .environment(\.stopShortcut, services.shortcut(for: .stopTurn).keyboardShortcut)
        .background { shortcutButtons }
        #if DEBUG
        .environment(services.debugPreview)
        .onChange(of: services.debugPreview.showsShowcase, initial: true, placeSample)
        .onChange(of: services.debugPreview.request?.id, openSample)
        #endif
        .onChange(of: services.projectsAwaitingSidebar, initial: true) {
            adoptPendingProjects()
        }
        .onChange(of: sidebar.draftProjectID) {
            applyPreferredProvider()
        }
        .onChange(of: services.projectOverrides) {
            applyPreferredProvider()
        }
        #endif
    }

    #if os(macOS)
    private var showsOnboarding: Bool {
        services.isOnboardingPresented || !onboarding.isCompleted || isLeavingOnboarding
    }

    /// The chat on screen: the open one, or the Debug menu's sample in its place.
    private var shownConversation: ConversationViewModel {
        #if DEBUG
        services.debugPreview.showcase ?? conversation
        #else
        conversation
        #endif
    }

    /// The changes on screen, its own.
    private var shownChanges: GitChangesViewModel {
        #if DEBUG
        services.debugPreview.workspace?.changes ?? gitInspector
        #else
        gitInspector
        #endif
    }

    private var activeProject: SidebarProject? {
        sidebar.selectedContext?.project ?? sidebar.draftProject
    }

    /// What the toolbar says of the chat on screen; nil only when there is no project to have one in.
    private var heading: ChatHeading? {
        #if DEBUG
        if let sample = services.debugPreview.workspace {
            return ChatHeading(
                id            : nil,
                title         : sample.title,
                project       : DebugWorkspace.project,
                git           : sample.git,
                onRename      : { sample.title = $0 },
                onChooseFolder: nil
            )
        }
        #endif
        guard let project = activeProject else { return nil }

        let thread = sidebar.selectedContext?.thread
        return ChatHeading(
            id            : thread?.id,
            title         : thread?.title ?? "New chat",
            project       : project.name,
            git           : toolbar.git,
            onRename      : thread.map { thread in { sidebar.renameThread(thread.id, to: $0) } },
            onChooseFolder: project.folderURL == nil ? { chooseFolder(for: project.id) } : nil
        )
    }

    private var contextButton: some View {
        let provider = shownConversation.composer.modelSelection.provider
        var limits   = services.planLimits[provider]?.current()
        var loadWeek = { await services.usageWeek() }
        var ask      = {
            if provider == .codex { await services.refreshCodexLimits() }
        }
        #if DEBUG
        if let sample = services.debugPreview.workspace {
            limits   = sample.limits
            loadWeek = { sample.week }
            ask      = {}
        }
        #endif
        return ContextButton(
            conversation: shownConversation,
            limits      : limits,
            loadWeek    : loadWeek,
            askForLimits: ask,
            onSettings  : {
                services.requestedSettingsTab = .providers
                openSettings()
            },
            isPresented : $showsUsage
        )
    }

    #if DEBUG
    /// The sample chat came or went, and what was open is of the other one.
    private func placeSample() {
        diffCard.close()
        showsUsage = false
        if let sample = services.debugPreview.showcase {
            sample.transcript.onShowChanges = { words in
                shownChanges.selectComparison(.uncommitted)
                diffCard.toggle(from: words)
            }
        } else if hasSampleDetails {
            hasSampleDetails     = false
            isInspectorPresented = false
        }
    }

    private func openSample() {
        // After the sample itself is on screen, for the usage to have its button there.
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            switch services.debugPreview.request?.part {
            case .usage:
                showsUsage = true
            case .details:
                hasSampleDetails     = hasSampleDetails || !isInspectorPresented
                isInspectorPresented = true
            case .changes:
                diffCard.open { nil }
            case nil:
                break
            }
        }
    }
    #endif

    private var showsSample: Bool {
        shownConversation !== conversation
    }

    /// Back to the open chat, as soon as another one is asked for.
    private func closeSample() {
        #if DEBUG
        services.debugPreview.showsShowcase = false
        #endif
    }

    /// Nothing to show, rather than nothing yet: a restored chat is empty until its rows are ready.
    private var isChatEmpty: Bool {
        !showsSample && conversation.transcript.isEmpty && hasCompletedInitialRestore
            && (sidebar.selectedThreadID == nil
                || sidebar.selectedThreadID == conversation.transcript.shownConversationID)
    }

    private var activeProjectFolderURL: URL? {
        activeProject?.folderURL
    }

    private var projectState: ChatToolbarModel.Refresh {
        ChatToolbarModel.Refresh(
            folder: activeProjectFolderURL,
            chat  : sidebar.selectedThreadID,
            count : projectRevision
        )
    }

    private var showsChanges: Bool {
        isInspectorPresented || diffCard.isOpen
    }

    private func refreshGitInspector() {
        gitInspector.load(directoryURL: activeProjectFolderURL)
    }

    private var conversationPane: some View {
        let activeProjectID = sidebar.selectedContext?.project.id ?? sidebar.draftProjectID
        let effectivePreferences = services.effectivePreferences(for: activeProjectID)
        let editorTypography = EditorTypography(
            family     : services.activeEditorFontFamily,
            size       : services.activeEditorFontSize,
            lineSpacing: services.activeEditorLineSpacingPts
        )

        let conversation = shownConversation

        return ZStack(alignment: .bottom) {
            Color(services.activeTheme.groundColorName)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                statusBanners(for: activeProjectID)

                // The rows go on under the toolbar, unless a banner is between them.
                GeometryReader { pane in
                    let toolbarHeight = pane.safeAreaInsets.top

                    ComposerHeightReader(composer: conversation.composer) { height in
                        TranscriptHost(
                            controller      : conversation.transcript,
                            topInset        : toolbarHeight,
                            bottomInset     : height,
                            preferences     : effectivePreferences,
                            editorTypography: editorTypography,
                            theme           : services.activeTheme
                        )
                    }
                    .overlay(alignment: .top) {
                        ToolbarFade(toolbarHeight: toolbarHeight)
                    }
                    .ignoresSafeArea(edges: .top)
                }
            }

            ZStack {
                if isChatEmpty {
                    ComposerHeightReader(composer: conversation.composer) { height in
                        NewChatHomeView(
                            services   : services,
                            projectName: sidebar.draftProject?.name
                        )
                        .padding(
                            .bottom,
                            height + 24
                        )
                    }
                    .transition(
                        .asymmetric(
                            insertion: .identity,
                            removal  : .opacity
                        )
                    )
                }
            }
            // A chat that starts lets go of it at once.
            .animation(.easeOut(duration: 0.16), value: isChatEmpty)

            ConversationComposer(
                viewModel             : conversation.composer,
                sendsWithCommandReturn: effectivePreferences.sendsWithCommandReturn,
                controls              : emptyComposerControls,
                onSend                : {
                    conversation.sendOrQueue()
                },
                onStop                : {
                    conversation.stop()
                },
                onAttach              : { sources in
                    conversation.attach(sources)
                },
                onSendNow             : { itemID in
                    conversation.sendNow(itemID)
                },
                onRevealQuote         : { messageID in
                    conversation.revealQuote(messageID)
                },
                quoteCard             : conversation.quoteCard,
                diff                  : (diffCard, shownChanges),
                onSteer               : {
                    conversation.steer()
                },
                projects              : sidebar.projects,
                selectedProjectID     : sidebar.draftProjectID,
                onSelectProject       : { projectID in
                    sidebar.draftProjectID = projectID
                },
                onChooseFolder        : chooseFolderForDraft,
                flight                : conversation.flight,
                pieces                : conversation.pieces,
                scrollPill            : conversation.transcript.scrollPill,
                onScrollToBottom      : {
                    conversation.transcript.scrollToBottom(animated: true)
                }
            )
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            toolbar.place(in: frame)
        }
        .id(ObjectIdentifier(conversation))
        .onChange(of: sidebar.projects) { _, updated in
            services.knownProjects = updated
        }
        .onChange(of: sidebar.selectedThreadID) {
            closeSample()
            diffCard.close()
            guard hasCompletedInitialRestore,
                  let selectedID = sidebar.selectedThreadID else { return }

            self.conversation.openConversation(selectedID)
        }
        .fileImporter(
            isPresented            : $isFolderImporterVisible,
            allowedContentTypes    : [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                if let relocatingID = relocatingProjectID {
                    sidebar.updateFolderURL(url, for: relocatingID)
                    dismissedMissingProjectIDs.remove(relocatingID)
                    relocatingProjectID = nil
                } else {
                    let project = sidebar.addProject(from: url)
                    sidebar.draftProjectID = project.id
                }
            } else {
                relocatingProjectID = nil
            }
        }
    }

    private func syncPreferencesToServices() {
        services.applyPreferences(
            theme         : onboarding.selectedTheme,
            fontFamily    : onboarding.editorFontFamily,
            fontSize      : onboarding.editorFontSize,
            lineSpacingPts: onboarding.editorLineSpacing.points,
            allowSafeReads: onboarding.defaultPermissionMode == .allowSafeReads
        )
        services.appearanceChoice = onboarding.appearanceChoice
        services.applyAppearance()
    }

    @ViewBuilder
    private func statusBanners(for activeProjectID: UUID?) -> some View {
        if services.didRecoverConversationsFromFile {
            ShellStatusBanner(
                tone       : .warning,
                title      : "History file recovered",
                message    : "The previous conversations file was unreadable and backed up safely in Application Support.",
                actionTitle: "OK",
                onAction   : {
                    services.didRecoverConversationsFromFile = false
                }
            )
        }

        if let errorMessage = services.conversationPersistenceError {
            ShellStatusBanner(
                tone     : .error,
                title    : "Could not save conversations",
                message  : errorMessage,
                onDismiss: {
                    services.conversationPersistenceError = nil
                }
            )
        }

        if let activeProjectID,
           !dismissedMissingProjectIDs.contains(activeProjectID),
           let status = sidebar.workspaceStatus(for: activeProjectID) {
            switch status {
            case .available:
                EmptyView()
            case .missing(let url):
                ShellStatusBanner(
                    tone       : .warning,
                    title      : "Project folder missing",
                    message    : "Could not find \(url.path). Locate the folder before sending.",
                    actionTitle: "Locate…",
                    onAction   : {
                        chooseFolder(for: activeProjectID)
                    },
                    onDismiss  : {
                        dismissedMissingProjectIDs.insert(activeProjectID)
                    }
                )
            case .notDirectory(let url):
                ShellStatusBanner(
                    tone       : .warning,
                    title      : "Project path is not a folder",
                    message    : "\(url.path) is not a directory. Choose a valid folder before sending.",
                    actionTitle: "Locate…",
                    onAction   : {
                        chooseFolder(for: activeProjectID)
                    },
                    onDismiss  : {
                        dismissedMissingProjectIDs.insert(activeProjectID)
                    }
                )
            }
        }
    }

    private var emptyComposerControls: ComposerBox.Controls {
        guard !showsSample, conversation.transcript.isEmpty else {
            return ComposerBox.Controls()
        }
        let composer = conversation.composer
        return ComposerBox.Controls(
            mode: AnyView(
                ComposerProjectPicker(
                    projectName: sidebar.draftProject?.name,
                    isPresented: Binding(
                        get: { composer.isBrowsingProjects },
                        set: { composer.isBrowsingProjects = $0 }
                    ),
                    anchorFrame: Binding(
                        get: { composer.projectButtonFrame },
                        set: { composer.projectButtonFrame = $0 }
                    )
                )
            )
        )
    }

    /// Links a project to its folder, or to another one.
    private func chooseFolder(for projectID: UUID) {
        relocatingProjectID     = projectID
        isFolderImporterVisible = true
    }

    private func chooseFolderForDraft() {
        // One that was called off before it was for another project.
        relocatingProjectID = nil
        Task { @MainActor in
            isFolderImporterVisible = true
        }
    }

    private func startNewThread() {
        let newID = UUID()
        closeSample()
        sidebar.beginNewThread()
        conversation.openConversation(newID)
        applyPreferredProvider()
    }

    /// Stops what the thread is doing and forgets it, on disk too. The one on screen gives way to a new chat first,
    /// so its composer is not saved as a draft of it.
    private func deleteThread(_ id: UUID) {
        if sidebar.selectedThreadID == id {
            startNewThread()
        }
        conversation.discardConversation(id)
        sidebar.removeThread(id)
        Task {
            await conversationSource.removeConversation(id)
        }
    }

    private func restoreConversations() async {
        guard !hasCompletedInitialRestore else { return }

        let store = services.conversationStore
        if store.storageURL == nil {
            conversation.loadSampleConversation()
            hasCompletedInitialRestore = true
            return
        }

        if await store.hasPersistedFile() {
            var (snapshot, didRecover) = await store.load()
            services.didRecoverConversationsFromFile = didRecover
            if !didRecover {
                snapshot.markInterruptedWork()
                await conversationSource.restoreState(
                    messages: snapshot.messagesByConversation,
                    events  : snapshot.eventsByConversation
                )
                sidebar.restore(from: snapshot)
                conversation.restoreSessionBindings(snapshot.sessionBindings)
                if let activeID = sidebar.selectedThreadID ?? snapshot.unsentThreadID {
                    conversation.restoreInitialConversation(
                        activeID,
                        drafts: snapshot.typedDrafts
                    )
                } else {
                    conversation.restoreDrafts(snapshot.typedDrafts)
                }
            }
        }

        hasCompletedInitialRestore = true
        wirePersistenceHooks()
    }

    private func wirePersistenceHooks() {
        let servicesRef     = services
        let sidebarRef      = sidebar
        let conversationRef = conversation
        let sourceRef       = conversationSource

        let schedule: @MainActor () -> Void = { [weak servicesRef, weak sidebarRef, weak conversationRef, weak sourceRef] in
            servicesRef?.scheduleConversationPersist { [weak sidebarRef, weak conversationRef, weak sourceRef] in
                guard let sidebarRef, let conversationRef, let sourceRef else { return nil }

                let sidebarParts = sidebarRef.exportSnapshotParts()
                let timeline     = await sourceRef.exportState()
                let bindings     = conversationRef.snapshotSessionBindings()
                let drafts       = conversationRef.snapshotDrafts()
                return PersistedConversationSnapshot(
                    projects        : sidebarParts.projects,
                    threads         : sidebarParts.threads,
                    messages        : PersistedConversationSnapshot.flattenMessages(timeline.messages),
                    events          : PersistedConversationSnapshot.flattenEvents(timeline.events),
                    sessionBindings : bindings,
                    selectedThreadID: sidebarParts.selectedThreadID,
                    draftProjectID  : sidebarParts.draftProjectID,
                    newThreadID     : sidebarParts.selectedThreadID == nil ? conversationRef.conversationID : nil,
                    drafts          : drafts
                )
            }
        }

        sidebarRef.onStateChanged = schedule
        conversationRef.onDraftsChanged = { _ in
            schedule()
        }
        conversationRef.composer.onDraftChanged = schedule
        conversationRef.onSessionBindingsChanged = { _ in
            schedule()
        }
        let sendableSchedule: @Sendable () -> Void = {
            Task { @MainActor in
                schedule()
            }
        }
        Task {
            await sourceRef.setOnMutation(sendableSchedule)
        }
    }

    /// Invisible buttons that give the recorded shortcuts an owner in this window.
    private var shortcutButtons: some View {
        Group {
            shortcutButton(.newChat, action: startNewThread)
            shortcutButton(.focusComposer) {
                conversation.composer.requestFocus()
            }
            shortcutButton(.modelPicker) {
                conversation.composer.isBrowsingModels.toggle()
            }
            shortcutButton(.projectPicker) {
                if conversation.transcript.isEmpty {
                    conversation.composer.isBrowsingProjects.toggle()
                }
            }
            shortcutButton(.searchSidebar) {
                sidebar.searchFocusRequest += 1
            }
        }
        .opacity(0)
        .accessibilityHidden(true)
        .disabled(services.isOnboardingPresented)
    }

    private func shortcutButton(
        _ action      : ShortcutAction,
        action perform: @escaping () -> Void
    ) -> some View {
        Button(action.title, action: perform)
            .keyboardShortcut(services.shortcut(for: action).keyboardShortcut)
            .focusable(false)
    }

    private func adoptPendingProjects() {
        guard !services.projectsAwaitingSidebar.isEmpty else { return }

        for project in services.projectsAwaitingSidebar {
            sidebar.adopt(project)
        }
        services.projectsAwaitingSidebar = []
    }

    /// Selects a project's preferred provider for the next session; a running chat is left alone.
    private func applyPreferredProvider() {
        let composer = conversation.composer
        guard sidebar.selectedThreadID == nil,
              let projectID = sidebar.draftProjectID,
              let provider = services.projectOverrides[projectID]?.preferredProvider,
              composer.modelSelection.provider != provider else { return }

        let info = composer.catalogues[provider]?.first
        guard let model = info?.id ?? provider.defaultModels.first else { return }

        composer.selectModel(
            ModelSelection(
                provider: provider,
                model   : model,
                effort  : info?.startingEffort ?? .medium
            )
        )
    }
    #endif
}

#if os(macOS)
#Preview("Shell · Dark") {
    ShellView(services: .makePreviewServices())
        .preferredColorScheme(.dark)
}

#Preview("Shell · Light") {
    ShellView(services: .makePreviewServices())
        .preferredColorScheme(.light)
}
#endif
