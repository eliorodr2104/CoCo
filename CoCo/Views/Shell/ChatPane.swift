#if os(macOS)
import SwiftUI

/// The chat on screen, with its composer and all that opens over it.
///
/// The window has it in its middle, or in `Details` beside the project's files. It is the same chat in both: what is said,
/// written, selected and scrolled to belongs to its models, and the two views of AppKit's go with them from one place to
/// the other.
struct ChatPane: View {

    let model       : ShellModel
    /// The open one, or the Debug menu's sample in its place.
    let conversation: ConversationViewModel

    /// The projects whose missing folder the person has read about.
    @Binding
    var dismissedMissingProjectIDs: Set<UUID>

    /// Links a project to its folder, or to another one.
    let onChooseFolder: (UUID) -> Void
    /// Has the new chat be in a folder that is no project yet.
    let onAddFolder   : () -> Void

    private var sidebar  : SidebarViewModel { model.sidebar }
    private var services : AppServices { model.services }
    private var diffCard : DiffCardModel { model.diffCard }
    private var terminals: TerminalWorkspaceModel { model.terminals }

    /// Nothing to show, rather than nothing yet: a restored chat is empty until its rows are ready.
    private var isChatEmpty: Bool {
        !model.showsSample && conversation.transcript.isEmpty && model.isRestored
            && (sidebar.selectedThreadID == nil
                || sidebar.selectedThreadID == conversation.transcript.shownConversationID)
    }

    var body: some View {
        let activeProjectID = sidebar.selectedContext?.project.id ?? sidebar.draftProjectID
        let effectivePreferences = services.effectivePreferences(for: activeProjectID)
        let editorTypography = EditorTypography(
            family     : services.activeEditorFontFamily,
            size       : services.activeEditorFontSize,
            lineSpacing: services.activeEditorLineSpacingPts
        )

        let terminalScope = model.terminalScope
        let hasTerminal   = !model.showsSample && terminals.card(in: terminalScope) != nil

        ZStack(alignment: .bottom) {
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
            if !model.showsSample {
                TerminalCardOverlay(
                    terminals     : terminals,
                    scope         : terminalScope,
                    composer      : conversation.composer,
                    quoteCard     : conversation.quoteCard,
                    diffCard      : diffCard,
                    onDocked      : model.showDocked,
                    onChooseFolder: model.activeProject.map { project in { onChooseFolder(project.id) } }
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
                diff                  : (diffCard, model.shownChanges),
                onSteer               : {
                    conversation.steer()
                },
                projects              : sidebar.projects,
                selectedProjectID     : sidebar.draftProjectID,
                onSelectProject       : { projectID in
                    sidebar.draftProjectID = projectID
                },
                onChooseFolder        : onAddFolder,
                flight                : conversation.flight,
                pieces                : conversation.pieces,
                field                 : conversation.field,
                // The terminal is where it would be.
                scrollPill            : hasTerminal ? nil : conversation.transcript.scrollPill,
                onScrollToBottom      : {
                    conversation.transcript.scrollToBottom(animated: true)
                }
            )
        }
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
           let status = model.toolbar.folderStatus {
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
                        onChooseFolder(activeProjectID)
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
                        onChooseFolder(activeProjectID)
                    },
                    onDismiss  : {
                        dismissedMissingProjectIDs.insert(activeProjectID)
                    }
                )
            }
        }
    }

    private var emptyComposerControls: ComposerBox.Controls {
        let conversation = model.conversation
        guard !model.showsSample, conversation.transcript.isEmpty else {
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
}
#endif
