#if os(macOS)
import SwiftUI

/// `Details`, the column beside a chat, with a tab in the toolbar for each thing that was opened in it: what changed in
/// its project as a tree, its commits, its worktrees, and terminals. There are none at first, only a card for each.
/// The changed lines themselves always open over the chat, in the glass above the composer.
struct ChatInspector: View {

    static let width       : CGFloat = 360
    /// The comparisons have to fit beside each other.
    static let minimumWidth: CGFloat = 320
    /// Over a part of the project, under the toolbar or the comparisons.
    private static let head: CGFloat = 12

    let changes : GitChangesViewModel
    /// Where a file's lines are shown.
    let card    : DiffCardModel
    let onOpen  : (URL) -> Void
    let onReveal: (URL) -> Void
    /// Opens a worktree as a project, with a new chat.
    let onOpenWorktree: (URL) -> Void
    /// Whether a chat or a terminal is working in a folder.
    let isInUse : (URL) -> Bool
    /// Links the project to its folder; nil when there is no project.
    let onChooseFolder: (() -> Void)?
    /// Opens a changed file in the app's own editor. Nil offers none.
    var onOpenInEditor: ((URL) -> Void)?

    /// What the middle of the window has beside it, in a tab before the others. Nil when that is nothing.
    var beside     : InspectorBeside?
    /// Whether it is what is looked at. Another tab that is chosen takes it back.
    var showsBeside: Binding<Bool> = .constant(true)

    /// Whether the column is there. Only its part of the toolbar follows it.
    var isPresented: Binding<Bool> = .constant(true)
    /// How much of the column is in the window, at each step of its opening. The column itself is not told: AppKit
    /// slides it in as wide as it will be. Only its part of the toolbar asks.
    var shownWidth : () -> CGFloat = { ChatInspector.width }

    /// The terminals of the chat on screen that are docked here, in the order of their tabs. One that is closed has to
    /// leave them as its end begins, not once it is over.
    var dockedTerminals: [any TerminalSessionProtocol] = []
    /// The terminal that is looked at, kept by whoever docks them, one for each chat: a new one is shown by setting it.
    /// Nil shows the project. It can be set before the terminal is docked, and is nil again once that one is gone.
    /// Without it `Details` keep their own, which only a press on a tab changes.
    var selectedTerminalID: Binding<UUID?>?
    /// Knows which terminal was just asked for, and so gets the keyboard.
    var terminals      : TerminalWorkspaceModel?
    /// The chat's, now: a terminal that was started in another folder says in which.
    var terminalScope  : TerminalScope?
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

    /// How wide the column is. It is another width at each step of a resize, and as a state of its own had the whole window
    /// laid out once more for each: only what asks for it hears of it.
    @Observable
    fileprivate final class Column {
        var width = ChatInspector.width
    }

    @State
    private var column = Column()

    /// Where the tab of the changes ends, from the column's edge and from the top of the window. Bound to what follows it, and
    /// never read here: it changes at each step of a scroll.
    @State
    private var root: CGPoint?

    @Environment(\.cocoTheme)
    private var theme

    private var terminalID: Binding<UUID?> { selectedTerminalID ?? $ownTerminalID }

    /// Whether the project's changes are there to be shown.
    private var isRead: Bool {
        changes.directoryURL != nil && !changes.isNotRepository && changes.errorMessage == nil && changes.workspace != nil
    }

    var body: some View {
        let docked = dockedTerminals.map(\.id)
        let chosen = InspectorTab.chosen(
            beside     : beside?.tab,
            showsBeside: showsBeside.wrappedValue,
            section    : changes.section,
            terminal   : terminalID.wrappedValue,
            among      : docked
        )

        // The column says how wide it goes. Asked for its smallest size too, as the window does at every change, it would
        // lay out its sections as narrow as they go for the answer.
        Color.clear
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column.width = $0 }
            .overlay(alignment: .top) { content(chosen, docked: docked) }
            .background(Color(theme.groundColorName))
            .toolbar { toolbar(chosen) }
    }

    private func toolbar(_ chosen: InspectorTab?) -> InspectorToolbar {
        InspectorToolbar(
            strip: InspectorTabStrip(
                beside   : beside,
                sections : changes.openSections,
                terminals: dockedTerminals,
                scope    : terminalScope,
                chosen   : chosen,
                onChoose : choose,
                onClose  : closing,
                root     : $root
            ),
            add        : InspectorAddMenu(onOpen: { choose(.section($0)) }, onNewTerminal: onNewTerminal),
            width      : { [column] in column.width },
            shownWidth : shownWidth,
            isPresented: isPresented
        )
    }

    /// What there is to fade from and to: the parts of the project go on into each other by themselves.
    private static func page(of tab: InspectorTab?) -> InspectorTab? {
        if case .section = tab { .section(.changes) } else { tab }
    }

    /// In the colours it has in the middle of the window. On the glass of this column text is paler, and the chat's code
    /// would not look like the same code in the editor beside it.
    private var besideContent: some View {
        beside?.content.environment(\.backgroundMaterial, nil)
    }

    private func content(_ chosen: InspectorTab?, docked: [UUID]) -> some View {
        ZStack(alignment: .top) {
            // They only fade into each other: `SectionPager`'s way would have a terminal out of focus and moving.
            switch chosen {
            case .chat:
                // The middle of the window takes what it shows at once, which leaves nothing here to fade, nor to come back
                // to if it is asked for again meanwhile.
                besideContent
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            case .file:
                besideContent
                    .transition(.opacity)
            case .section(let section):
                project(section)
                    .transition(.opacity)
            case .terminal(let id):
                if let session = dockedTerminals.first(where: { $0.id == id }) {
                    InspectorTerminalPane(session: session, terminals: terminals, onClose: closing(.terminal(id)))
                        .id(id)
                        .transition(.opacity)
                }
            case nil:
                InspectorEmptyState(
                    hasFolder     : changes.directoryURL != nil,
                    isRepository  : !changes.isNotRepository,
                    onOpen        : { choose(.section($0)) },
                    onNewTerminal : onNewTerminal,
                    onChooseFolder: onChooseFolder
                )
                .transition(.opacity)
            }
        }
        .animation(SectionTransition.reduced, value: Self.page(of: chosen))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: changes.directoryURL) {
            folded = []
            origin = nil
        }
        .onChange(of: docked) { old, new in
            if InspectorTab.isGone(terminalID.wrappedValue, from: old, to: new) { terminalID.wrappedValue = nil }
            // Or the question would come back with its chat.
            if InspectorTab.isGone(leaving, from: old, to: new) { leaving = nil }
        }
        .alert(
            "Terminate running command?",
            isPresented: Binding(get: { leaving.map(docked.contains) ?? false }, set: { if !$0 { leaving = nil } }),
            presenting : dockedTerminals.first { $0.id == leaving }
        ) { session in
            Button("Terminate", role: .destructive) { onCloseTerminal?(session.id) }
            Button("Cancel", role: .cancel) {}
        } message: { session in
            Text("“\(InspectorTabItem.name(of: session.title))” is still running. Closing its terminal ends it, with everything started in it.")
        }
    }

    private func choose(_ tab: InspectorTab) {
        switch tab {
        case .chat, .file:
            showsBeside.wrappedValue = true
        case .section(let section):
            showsBeside.wrappedValue = false
            terminalID.wrappedValue  = nil
            changes.select(section)
        case .terminal(let id):
            showsBeside.wrappedValue = false
            terminalID.wrappedValue  = id
        }
    }

    /// What closes a tab; nil for a terminal that can not be closed from here, and for the chat, which stays beside the
    /// files.
    private func closing(_ tab: InspectorTab) -> (() -> Void)? {
        switch tab {
        case .chat, .file:
            return beside?.onClose
        case .section(let section):
            return { changes.close(section) }
        case .terminal(let id):
            guard let onCloseTerminal else { return nil }

            return {
                if let session = dockedTerminals.first(where: { $0.id == id }), InspectorTab.asksBeforeClosing(session.state) {
                    leaving = id
                } else {
                    onCloseTerminal(id)
                }
            }
        }
    }

    private func project(_ section: GitSection) -> some View {
        VStack(spacing: 0) {
            InspectorHead(changes: changes, isShown: isRead && section == .changes, root: $root)
            SectionPager(sections: changes.openSections, chosen: section, page: page)
                .padding(.top, Self.head)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // What was half written is of its own project.
        .id(changes.directoryURL)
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
                    onEdit    : onOpenInEditor,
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
