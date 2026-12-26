#if os(macOS)
import SwiftUI

/// `Details`, the column beside a chat: what changed in its project as a tree, its commits, its worktrees and the
/// terminals docked there. The changed lines themselves always open over the chat, in the glass above the composer.
struct ChatInspector: View {

    static let width       : CGFloat = 360
    /// The comparisons have to fit beside each other.
    static let minimumWidth: CGFloat = 320

    let changes : GitChangesViewModel
    /// Where a file's lines are shown.
    let card    : DiffCardModel
    let onOpen  : (URL) -> Void
    let onReveal: (URL) -> Void
    /// Opens a worktree as a project, with a new chat.
    let onOpenWorktree: (URL) -> Void
    /// Whether a chat is working in a folder.
    let isInUse : (URL) -> Bool
    /// Links the project to its folder; nil when there is no project.
    let onChooseFolder: (() -> Void)?

    /// The terminals of the chat on screen that are docked here, in the order of their tabs. One that is closed has to
    /// leave them as its end begins, not once it is over.
    var dockedTerminals: [any TerminalSessionProtocol] = []
    /// The terminal that is looked at, kept by whoever docks them, one for each chat: a new one is shown by setting it.
    /// Nil shows the project. It can be set before the terminal is docked, and is nil again once that one is gone.
    /// Without it `Details` keep their own, which only a press on a tab changes.
    var selectedTerminalID: Binding<UUID?>?
    /// Docks a new terminal and chooses it. Nil offers none.
    var onNewTerminal  : (() -> Void)?
    /// Ends a terminal for good and takes it out of `dockedTerminals`. The person was asked already if its shell was
    /// running, so it is to be done without another question. Nil offers no way to close them here.
    var onCloseTerminal: ((UUID) -> Void)?

    /// The folders whose files are put away, in every comparison.
    @State
    private var folded: Set<String> = []

    /// The commit a new worktree is to start from.
    @State
    private var origin: GitHistory.Commit?

    /// The terminal that is about to be ended, once the person says so.
    @State
    private var leaving: UUID?

    @State
    private var ownTerminalID: UUID?

    @Environment(\.cocoTheme)
    private var theme

    private var terminalID: Binding<UUID?> { selectedTerminalID ?? $ownTerminalID }

    /// Whether the project's changes are there to be shown.
    private var isRead: Bool {
        changes.directoryURL != nil && !changes.isNotRepository && changes.errorMessage == nil && changes.workspace != nil
    }

    var body: some View {
        // The column says how wide it goes. Asked for its smallest size too, as the window does at every change, it would
        // lay out its sections as narrow as they go for the answer.
        Color.clear
            .overlay(alignment: .top) { content }
            .background(Color(theme.groundColorName))
    }

    private var content: some View {
        let terminals = dockedTerminals.map(\.id)
        let chosen    = InspectorTab.chosen(section: changes.section, terminal: terminalID.wrappedValue, among: terminals)
        let shown     = dockedTerminals.first { chosen == .terminal($0.id) }

        return Group {
            // A terminal needs no repository, so its tabs are there without one.
            if isRead || !dockedTerminals.isEmpty || onNewTerminal != nil {
                VStack(spacing: 0) {
                    InspectorHead(
                        changes  : changes,
                        terminals: dockedTerminals,
                        chosen   : chosen,
                        isRead   : isRead,
                        onChoose : choose,
                        onNew    : onNewTerminal,
                        onClose  : onCloseTerminal.map { _ in close }
                    )
                    ZStack(alignment: .top) {
                        if let shown {
                            InspectorTerminalPane(session: shown, onClose: onCloseTerminal.map { _ in { close(shown) } })
                                .id(shown.id)
                                // It only fades: `SectionPager`'s way would have it out of focus and moving.
                                .transition(.opacity)
                        } else {
                            SectionPager(sections: GitSection.allCases, chosen: changes.section, page: page)
                                .transition(.opacity)
                        }
                    }
                    .animation(SectionTransition.reduced, value: shown?.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                // What was folded, or half written, is of its own project.
                .id(changes.directoryURL)
                .onChange(of: changes.directoryURL) {
                    folded = []
                    origin = nil
                }
            } else {
                note
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: terminals) { old, new in
            if InspectorTab.isGone(terminalID.wrappedValue, from: old, to: new) { choose(.section(.changes)) }
            // Or the question would come back with its chat.
            if InspectorTab.isGone(leaving, from: old, to: new) { leaving = nil }
        }
        .alert(
            "Terminate running command?",
            isPresented: Binding(get: { leaving.map(terminals.contains) ?? false }, set: { if !$0 { leaving = nil } }),
            presenting : dockedTerminals.first { $0.id == leaving }
        ) { session in
            Button("Terminate", role: .destructive) { onCloseTerminal?(session.id) }
            Button("Cancel", role: .cancel) {}
        } message: { session in
            Text("“\(InspectorTerminalTab.name(of: session.title))” is still running. Closing its terminal ends it, with everything started in it.")
        }
    }

    private func choose(_ tab: InspectorTab) {
        switch tab {
        case .section(let section):
            terminalID.wrappedValue = nil
            changes.select(section)
        case .terminal(let id):
            terminalID.wrappedValue = id
        }
    }

    private func close(_ session: any TerminalSessionProtocol) {
        if InspectorTab.asksBeforeClosing(session.state) {
            leaving = session.id
        } else {
            onCloseTerminal?(session.id)
        }
    }

    /// What there is to say when there is nothing to show of the project.
    @ViewBuilder
    private var note: some View {
        if changes.directoryURL == nil {
            InspectorNote(
                symbol : "folder",
                title  : "No project folder",
                message: "Choose one to see its branch and its changes",
                action : onChooseFolder.map { ("Choose Folder…", $0) }
            )
        } else if changes.isNotRepository {
            InspectorNote(
                symbol : "folder",
                title  : "Not a Git repository",
                message: "Changes show here once the folder is one"
            )
        } else if let error = changes.errorMessage {
            InspectorNote(
                symbol : "exclamationmark.triangle",
                title  : "Can’t read the changes",
                message: error
            )
        }
    }

    @ViewBuilder
    private func page(_ section: GitSection) -> some View {
        switch section {
        case _ where !isRead:
            note
        case .changes:
            SectionPager(sections: changes.comparisons, chosen: changes.comparison) { comparison in
                ChangeTree(
                    changes   : changes,
                    comparison: comparison,
                    card      : card,
                    onOpen    : onOpen,
                    onReveal  : onReveal,
                    folded    : $folded
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        case .commits:
            CommitTree(changes: changes) { commit in
                origin = commit
                changes.select(.worktrees)
            }
        case .worktrees:
            WorktreeList(
                changes : changes,
                origin  : $origin,
                onOpen  : onOpenWorktree,
                onReveal: onReveal,
                isInUse : isInUse
            )
        }
    }
}
#endif
