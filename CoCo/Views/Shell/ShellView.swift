//
//  ShellView.swift
//  CoCo
//
//  Created by Eliomar on 20/12/2026.
//

import SwiftUI
import UniformTypeIdentifiers

struct ShellView: View {

    #if os(macOS)
    /// What the window shows. It is not the window's own, and goes on without it.
    let model: ShellModel

    private var sidebar     : SidebarViewModel { model.sidebar }
    private var conversation: ConversationViewModel { model.conversation }
    private var onboarding  : OnboardingViewModel { model.onboarding }
    private var services    : AppServices { model.services }
    private var gitInspector: GitChangesViewModel { model.changes }
    private var diffCard    : DiffCardModel { model.diffCard }
    private var toolbar     : ChatToolbarModel { model.toolbar }
    private var terminals   : TerminalWorkspaceModel { model.terminals }

    /// Whether `Details` are there. Bound to what shows them, and never read here: the whole window would follow it.
    @State
    private var isInspectorPresented: Bool = false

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

    /// The way out before a restart into a new version, and the way in after it.
    @State
    private var curtain = UpdateCurtain()

    /// Whether the sidebar is there.
    @State
    private var columns: NavigationSplitViewVisibility = .automatic

    /// Where the chat is in the window, for its title to make room when something comes to the toolbar.
    @State
    private var pane: CGRect = .zero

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

    #else
    @State
    private var sidebar = SidebarViewModel()

    @State
    private var columns: NavigationSplitViewVisibility = .automatic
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
        .overlay {
            if let highlights = services.updates.whatsNew, !showsOnboarding {
                WhatsNewCard(
                    highlights: highlights,
                    onOpen    : { tab in
                        services.requestedSettingsTab = tab
                        openSettings()
                    },
                    onDismiss : services.updates.dismissWhatsNew
                )
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: services.updates.whatsNew == nil)
        .background {
            WindowAnchor(view: curtain.anchor(isArriving: services.updates.isArriving))
        }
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
                onboarding.syncFromServices()
            }
        }
        // Settings can be open beside the onboarding, and what is revoked there stays so.
        .onChange(of: services.allowSafeReads) {
            onboarding.syncFromServices()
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
            services.updates.closeCurtain = { [curtain] in await curtain.close() }
            services.updates.openCurtain  = { [curtain] in curtain.reopen() }
            guard services.updates.isArriving else { return }

            await curtain.open(ground: NSColor(Color(services.activeTheme.groundColorName))) { model.isRestored }
            services.updates.noteArrival()
        }
        .task {
            await model.restore()
            // It may have changed while no window was there to follow it.
            model.openSelectedThread()
        }
        .onAppear {
            services.knownProjects = sidebar.projects
            services.applyAppearance()
        }
        .onDisappear {
            conversation.stopPreopening()
        }
        #else
        mainSplitView
        #endif
    }

    private var mainSplitView: some View {
        NavigationSplitView(columnVisibility: $columns) {
            #if os(macOS)
            OnboardingDeparturePart(stage: .sidebar) {
                SidebarView(
                    viewModel     : sidebar,
                    onNewChat     : startNewThread,
                    onDeleteThread: model.deleteThread
                )
            }
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(
                min  : 220,
                ideal: 272,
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
                                toolbar       : toolbar,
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

                    if services.updates.showsBadge {
                        ToolbarItem(placement: .primaryAction) {
                            UpdateBadge(model: services.updates, theme: services.activeTheme)
                        }
                        // On a glass of its own, apart from the chat's buttons.
                        ToolbarSpacer(.fixed, placement: .primaryAction)
                    }

                    if !hiddenTerminals.isEmpty {
                        ToolbarItem(placement: .primaryAction) {
                            ActiveTerminalsBadge(sessions: hiddenTerminals, onOpen: terminals.reopenBackgroundSession)
                        }
                        ToolbarSpacer(.fixed, placement: .primaryAction)
                    }

                    ToolbarItemGroup(placement: .primaryAction) {
                        contextButton

                        DetailsButton(isPresented: $isInspectorPresented)
                    }
                }
                .inspector(isPresented: $isInspectorPresented) {
                    inspector
                        .inspectorColumnWidth(
                            min  : ChatInspector.minimumWidth,
                            ideal: ChatInspector.width,
                            // Wide enough for a terminal's 80 columns.
                            max  : 680
                        )
                }
                .modifier(
                    ProjectChangesReader(
                        services    : services,
                        changes     : gitInspector,
                        card        : diffCard,
                        project     : projectState,
                        showsDetails: $isInspectorPresented
                    )
                )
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
        .overlay {
            // It would stay over the chat when the sidebar is put away.
            Group {
                if columns != .detailOnly {
                    SidebarToolbarLayer(model: sidebar, onNewChat: startNewThread)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.14), value: columns == .detailOnly)
        }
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
            model.applyPreferredProvider()
        }
        .onChange(of: services.projectOverrides) {
            model.applyPreferredProvider()
        }
        .onChange(of: services.apiProfiles.map(\.configuration), initial: true) {
            model.offerAPIProfiles()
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

    /// `Details`, apart from the toolbar and the rest: together they are too much for the compiler.
    private var inspector: some View {
        ChatInspector(
            changes           : shownChanges,
            card              : diffCard,
            onOpen            : { workspace.open($0) },
            onReveal          : { workspace.reveal($0) },
            onOpenWorktree    : openWorktree,
            isInUse           : isInUse,
            onChooseFolder    : activeProject.map { project in { chooseFolder(for: project.id) } },
            dockedTerminals   : showsSample ? [] : terminals.dockedSessions(in: model.terminalScope),
            selectedTerminalID: Binding(get: { model.selectedTerminalID }, set: { model.selectedTerminalID = $0 }),
            onNewTerminal     : showsSample ? nil : { model.openNewTerminal() },
            onCloseTerminal   : { id in Task { await terminals.terminateSession(id) } }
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
            case .details(let section):
                hasSampleDetails     = hasSampleDetails || !isInspectorPresented
                isInspectorPresented = true
                shownChanges.select(section)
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
        !showsSample && conversation.transcript.isEmpty && model.isRestored
            && (sidebar.selectedThreadID == nil
                || sidebar.selectedThreadID == conversation.transcript.shownConversationID)
    }

    /// The open chat's terminals that go on out of sight.
    private var hiddenTerminals: [any TerminalSessionProtocol] {
        showsSample ? [] : terminals.backgroundSessions(in: model.terminalScope)
    }

    /// The room the badges take from the chat's title.
    private var takenToolbarRoom: CGFloat {
        (services.updates.showsBadge ? UpdateBadge.width : 0) + (hiddenTerminals.isEmpty ? 0 : ActiveTerminalsBadge.width)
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

    private var conversationPane: some View {
        let activeProjectID = sidebar.selectedContext?.project.id ?? sidebar.draftProjectID
        let effectivePreferences = services.effectivePreferences(for: activeProjectID)
        let editorTypography = EditorTypography(
            family     : services.activeEditorFontFamily,
            size       : services.activeEditorFontSize,
            lineSpacing: services.activeEditorLineSpacingPts
        )

        let conversation  = shownConversation
        let terminalScope = model.terminalScope
        let hasTerminal   = !showsSample && terminals.card(in: terminalScope) != nil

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
                    OnboardingDeparturePart(stage: .home) {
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

            // Under the composer, whose panels open over it.
            if !showsSample {
                TerminalCardOverlay(
                    terminals     : terminals,
                    scope         : terminalScope,
                    composer      : conversation.composer,
                    quoteCard     : conversation.quoteCard,
                    diffCard      : diffCard,
                    onDocked      : { isInspectorPresented = true },
                    onChooseFolder: activeProject.map { project in { chooseFolder(for: project.id) } }
                )
            }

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
                // The terminal is where it would be.
                scrollPill            : hasTerminal ? nil : conversation.transcript.scrollPill,
                onScrollToBottom      : {
                    conversation.transcript.scrollToBottom(animated: true)
                }
            )
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            pane = frame
            toolbar.place(in: frame, taken: takenToolbarRoom)
        }
        .onChange(of: takenToolbarRoom) { _, taken in
            toolbar.place(in: pane, taken: taken)
        }
        .task(id: [conversation.conversationID.uuidString, conversation.composer.modelSelection.provider.rawValue]) {
            await conversation.offerPermissionModes()
        }
        .id(ObjectIdentifier(conversation))
        .onChange(of: sidebar.projects) { _, updated in
            services.knownProjects = updated
        }
        .onChange(of: sidebar.selectedThreadID) {
            closeSample()
            diffCard.close()
            model.openSelectedThread()
        }
        .fileImporter(
            isPresented            : $isFolderImporterVisible,
            allowedContentTypes    : [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                if let relocatingID = relocatingProjectID {
                    sidebar.updateFolderURL(url, for: relocatingID)
                    // It may be where it was, and there again.
                    projectRevision += 1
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
        onboarding.applyToServices()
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
           let status = toolbar.folderStatus {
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

    /// A worktree is a project of its own, with a new chat in it. The sample's are not on disk.
    private func openWorktree(at folder: URL) {
        guard !showsSample else { return }

        sidebar.draftProjectID = sidebar.addProject(from: folder).id
        startNewThread()
    }

    /// Whether an agent works in `folder`, or waits for an answer there.
    private func isInUse(_ folder: URL) -> Bool {
        let path = folder.resolvingSymlinksInPath().path
        return sidebar.projects.contains { project in
            guard let place = project.folderURL?.resolvingSymlinksInPath().path, place == path || place.hasPrefix(path + "/") else { return false }

            return project.threads.contains { $0.status == .working || $0.status == .waiting }
        }
    }

    private func startNewThread() {
        closeSample()
        model.startNewThread()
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
    #endif
}

#if os(macOS)
#Preview("Shell · Dark") {
    ShellView(model: ShellModel(services: .makePreviewServices()))
        .preferredColorScheme(.dark)
}

#Preview("Shell · Light") {
    ShellView(model: ShellModel(services: .makePreviewServices()))
        .preferredColorScheme(.light)
}
#endif
