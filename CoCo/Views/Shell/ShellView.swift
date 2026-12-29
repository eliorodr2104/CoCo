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
    @Bindable
    var model: ShellModel

    private var sidebar     : SidebarViewModel { model.sidebar }
    private var conversation: ConversationViewModel { model.conversation }
    private var onboarding  : OnboardingViewModel { model.onboarding }
    private var services    : AppServices { model.services }
    private var gitInspector: GitChangesViewModel { model.changes }
    private var diffCard    : DiffCardModel { model.diffCard }
    private var toolbar     : ChatToolbarModel { model.toolbar }
    private var terminals   : TerminalWorkspaceModel { model.terminals }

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

    /// The usage under the toolbar's ring.
    @State
    private var showsUsage: Bool = false

    @Environment(\.openSettings)
    private var openSettings

    @Environment(\.openWindow)
    private var openWindow

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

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
        .environment(\.editorTypography, services.editorTypography)
        .environment(\.editorPreferences, services.appPreferences.editor)
        .environment(\.editorGrammars, BundledGrammars())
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
            model.openMainWindow     = { [openWindow] in openWindow(id: "main") }
            model.openSettingsWindow = { [openSettings] in openSettings() }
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
                    viewModel       : sidebar,
                    onNewChat       : startNewThread,
                    onDeleteThread  : model.deleteThread,
                    runningTerminals: { terminals.runningSessions(of: $0).count },
                    files           : model.editor.mode == .files ? AnyView(projectFiles) : nil
                )
            }
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(
                min  : WindowRoom.sidebar,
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
            DetailsSplit(isPresented: $model.showsDetails, link: model.detailsLink) {
                workspacePane
            } details: {
                detailsColumn
            }
            // Seen through the line between the two.
            .background(Color(services.activeTheme.groundColorName))
            .ignoresSafeArea()
            .navigationTitle(sidebar.windowTitle)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    if let heading {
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
                }
                .sharedBackgroundVisibility(.hidden)

                ToolbarSpacer(.flexible)

                if services.updates.showsBadge {
                    ToolbarItem(placement: .primaryAction) {
                        UpdateBadge(model: services.updates, theme: services.activeTheme)
                    }
                    // On a glass of its own, apart from the chat's buttons.
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }

                HiddenTerminalsItem(model: model)

                // On the toolbar's glass: it moves with its item in the step that moves the edge of `Details`, and glass that
                // SwiftUI draws comes only after it.
                ToolbarItem(placement: .primaryAction) {
                    WorkspaceModePicker(model: model)
                }

                ToolbarSpacer(.fixed, placement: .primaryAction)

                ToolbarItem(placement: .primaryAction) {
                    contextButton
                }

                DetailsToolbar(column: detailsColumn)
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .global).maxX
            } action: { edge in
                toolbar.windowEdge = edge
            }
            .modifier(
                ProjectChangesReader(
                    services    : services,
                    changes     : gitInspector,
                    card        : diffCard,
                    project     : projectState,
                    showsDetails: $model.showsDetails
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
            .modifier(DetailsRoom(model: model))
            #else
            Text("CoCo")
                .navigationTitle(sidebar.windowTitle)
            #endif
        }
        .navigationTitle(sidebar.windowTitle)
        #if os(macOS)
        .modifier(WindowRoom(model: model, hasSidebar: columns != .detailOnly))
        .overlay {
            // It would stay over the chat when the sidebar is put away.
            Group {
                if columns != .detailOnly {
                    SidebarToolbarLayer(
                        model     : sidebar,
                        showsFiles: model.editor.mode == .files,
                        tree      : model.editor.session?.tree,
                        onSubmit  : model.openFoundFile,
                        onNewChat : startNewThread
                    )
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
        .focusedSceneValue(\.editorSession, model.editor.mode == .files ? model.editor.session : nil)
        .environment(\.stopShortcut, services.shortcut(for: .stopTurn).keyboardShortcut)
        .environment(\.editorShortcuts, services.shortcuts)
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
        .onChange(of: services.appPreferences.disabledProviders) {
            model.followDisabledProviders()
        }
        #endif
    }

    #if os(macOS)
    private var showsOnboarding: Bool {
        services.isOnboardingPresented || !onboarding.isCompleted || isLeavingOnboarding
    }

    /// The chat on screen: the open one, or the Debug menu's sample in its place.
    private var shownConversation: ConversationViewModel { model.shownConversation }

    /// The changes on screen, its own.
    private var shownChanges: GitChangesViewModel { model.shownChanges }

    private var activeProject: SidebarProject? { model.activeProject }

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
        var pool     = services.pool(for: provider)
        var ask      = { [pool] in
            if provider == .codex { await services.refreshCodexLimits() }
            await pool?.refreshLimitsUnasked()
        }
        #if DEBUG
        if let sample = services.debugPreview.workspace {
            limits   = sample.limits
            pool     = nil
            loadWeek = { sample.week }
            ask      = {}
        }
        #endif
        return ContextButton(
            conversation: shownConversation,
            limits      : limits,
            pool        : pool,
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
        } else if model.hasSampleDetails {
            model.hasSampleDetails = false
            model.showsDetails     = false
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
                model.hasSampleDetails = model.hasSampleDetails || !model.showsDetails
                model.showsDetails     = true
                shownChanges.select(section)
            case .changes:
                diffCard.open { nil }
            case nil:
                break
            }
        }
    }
    #endif

    private var showsSample: Bool { model.showsSample }

    /// Back to the open chat, as soon as another one is asked for.
    private func closeSample() {
        #if DEBUG
        services.debugPreview.showsShowcase = false
        #endif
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

    private var chatPane: some View {
        ChatPane(
            model                     : model,
            conversation              : shownConversation,
            dismissedMissingProjectIDs: $dismissedMissingProjectIDs,
            onChooseFolder            : chooseFolder,
            onAddFolder               : chooseFolderForDraft
        )
        // Its transcript and its field are the same in the middle and in `Details`, and in one of them at a time. `Details`
        // that are closed do not hear that they are gone, and would not ask for them back.
        .id([AnyHashable(ObjectIdentifier(shownConversation)), model.editor.visit])
    }

    private var detailsColumn: DetailsColumn {
        DetailsColumn(
            model         : model,
            chat          : AnyView(chatPane),
            onChooseFolder: chooseFolder,
            onOpenWorktree: openWorktree
        )
    }

    /// The middle of the window: the chat, or the project's files while the chat is in `Details` beside them.
    private var workspacePane: some View {
        let conversation = shownConversation
        let mode         = model.editor.mode

        return ZStack {
            Color(services.activeTheme.groundColorName)
                .ignoresSafeArea()

            switch mode {
            case .chat:
                // What it shows goes to its other place at once, which leaves nothing here to fade.
                chatPane
                    .transition(.identity)
            case .files:
                EditorPane(
                    editor        : model.editor,
                    onChooseFolder: chooseFolderForFiles,
                    onOpen        : { model.workspace.open($0) },
                    onReveal      : { model.workspace.reveal($0) },
                    isKeyboardFree: { model.isKeyboardFree }
                )
                // An animation of its own: with one for all of the pane the composer's glass would arrive too, and the whole
                // composer be drawn again at each step of that. The glass there is while no file is open does not fade either.
                .transition(
                    model.editor.session.map { $0.active == nil } == true
                        ? .identity
                        : .opacity.animation(reducesMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.28))
                )
            }
        }
        .modifier(TitleRoom(model: model))
        .task(id: [conversation.conversationID.uuidString, conversation.composer.modelSelection.provider.rawValue]) {
            await conversation.offerPermissionModes()
        }
        .onChange(of: activeProjectFolderURL, initial: true) { _, folder in
            model.editor.show(folder)
        }
        .onChange(of: diffCard.isOpen) { _, isOpen in
            model.followDiffCard(isOpen: isOpen)
        }
        .onChange(of: sidebar.projects) { _, updated in
            services.knownProjects = updated
        }
        .onChange(of: sidebar.selectedThreadID) {
            closeSample()
            diffCard.close()
            model.closePreview()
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

    /// The project's files in the sidebar, in place of the chats.
    @ViewBuilder
    private var projectFiles: some View {
        if let session = model.editor.session, let project = activeProject {
            FileTreeView(
                session       : session,
                project       : project.name,
                toolbar       : toolbar,
                onOpen        : { model.openInEditor($0, isTransient: $1, revealsInTree: $2) },
                onReveal      : { model.workspace.reveal($0) },
                onChooseFolder: chooseFolderForFiles,
                git           : model.git,
                onShowChanges : showInDetails,
                onGitChanged  : { gitInspector.refresh() }
            )
            .id(ObjectIdentifier(session))
        } else {
            SidebarFolderNote(words: "No project folder", onChooseFolder: chooseFolderForFiles)
        }
    }

    /// Puts `Details` on a file that is not committed, by its path in the repository.
    private func showInDetails(_ path: String) {
        model.showsDetails = true
        model.showsBeside  = false
        gitInspector.selectComparison(.uncommitted)
        gitInspector.select(.changes)
        if let change = gitInspector.files.first(where: { $0.path == path }) { gitInspector.select(change) }
    }

    private func chooseFolderForFiles() {
        if let activeProject { chooseFolder(for: activeProject.id) } else { chooseFolderForDraft() }
    }

    private func syncPreferencesToServices() {
        onboarding.applyToServices()
        services.applyAppearance()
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

    private func startNewThread() {
        closeSample()
        model.startNewThread()
    }

    /// Invisible buttons that give the recorded shortcuts an owner in this window.
    private var shortcutButtons: some View {
        Group {
            shortcutButton(.newChat, action: startNewThread)
            shortcutButton(.focusComposer, action: model.focusComposer)
            shortcutButton(.modelPicker) {
                model.revealChat()
                conversation.composer.isBrowsingModels.toggle()
            }
            shortcutButton(.projectPicker) {
                if conversation.transcript.isEmpty {
                    model.revealChat()
                    conversation.composer.isBrowsingProjects.toggle()
                }
            }
            shortcutButton(.switchFiles) {
                model.go(to: model.editor.mode == .chat ? .files : .chat)
            }
            shortcutButton(.searchSidebar) {
                sidebar.searchFocusRequest += 1
            }
            // ⌘+ as well as ⌘=, which the menu has: on many keyboards the plus is above the equals sign.
            if services.shortcut(for: .increaseFontSize) == ShortcutAction.increaseFontSize.defaultBinding,
               model.editor.mode == .files, model.editor.session?.active != nil {
                Button(ShortcutAction.increaseFontSize.title) { services.zoomEditorFont(by: 1) }
                    .keyboardShortcut("+", modifiers: .command)
                    .focusable(false)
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
// These follow `Details` in a body of their own, not in the window's.

/// The terminals of the open chat that nothing on screen shows.
private struct HiddenTerminalsItem: ToolbarContent {

    let model: ShellModel

    var body: some ToolbarContent {
        let hidden = model.hiddenTerminals

        if !hidden.isEmpty {
            ToolbarItem(placement: .primaryAction) {
                ActiveTerminalsBadge(sessions: hidden, scope: model.terminalScope, onOpen: model.showTerminal)
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
    }
}

/// Keeps the middle of the window wide enough for the chat with `Details` beside it, whatever the sidebar takes.
private struct DetailsRoom: ViewModifier {

    let model: ShellModel

    static func width(for model: ShellModel) -> CGFloat {
        DetailsSplitController.minimumMain + (model.showsDetails ? model.detailsLink.restingWidth : 0)
    }

    func body(content: Content) -> some View {
        content.navigationSplitViewColumnWidth(min: Self.width(for: model), ideal: 640)
    }
}

/// Has the window go as narrow as all in it does. SwiftUI measures a split view for that only once, and would keep the room
/// of `Details` that are closed by now.
private struct WindowRoom: ViewModifier {

    /// Of the sidebar, at its narrowest.
    static let sidebar: CGFloat = 220

    let model     : ShellModel
    let hasSidebar: Bool

    func body(content: Content) -> some View {
        content.frame(minWidth: DetailsRoom.width(for: model) + (hasSidebar ? Self.sidebar : 0))
    }
}

/// Has the chat's title make room when something comes to the toolbar.
private struct TitleRoom: ViewModifier {

    let model: ShellModel

    private var taken: CGFloat {
        WorkspaceModePicker.width + 8
            + (model.services.updates.showsBadge ? UpdateBadge.width : 0)
            + (model.hiddenTerminals.isEmpty ? 0 : ActiveTerminalsBadge.width)
    }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                model.toolbar.place(in: frame, taken: taken)
            }
            .onChange(of: taken) { _, taken in
                model.toolbar.place(in: model.toolbar.pane, taken: taken)
            }
    }
}

#Preview("Shell · Dark") {
    ShellView(model: ShellModel(services: .makePreviewServices()))
        .preferredColorScheme(.dark)
}

#Preview("Shell · Light") {
    ShellView(model: ShellModel(services: .makePreviewServices()))
        .preferredColorScheme(.light)
}
#endif
