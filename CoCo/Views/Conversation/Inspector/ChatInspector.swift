#if os(macOS)
import SwiftUI

/// `Details`, the column beside a chat: what changed in its project as a tree, its commits and its worktrees. The
/// changed lines themselves always open over the chat, in the glass above the composer.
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

    /// The folders whose files are put away, in every comparison.
    @State
    private var folded: Set<String> = []

    /// The commit a new worktree is to start from.
    @State
    private var origin: GitHistory.Commit?

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        // The column says how wide it goes. Asked for its smallest size too, as the window does at every change, it would
        // lay out its sections as narrow as they go for the answer.
        Color.clear
            .overlay(alignment: .top) { content }
            .background(Color(theme.groundColorName))
    }

    private var content: some View {
        Group {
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
            } else if changes.workspace != nil {
                VStack(spacing: 0) {
                    InspectorHead(changes: changes)
                    SectionPager(sections: GitSection.allCases, chosen: changes.section, page: page)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                // What was folded, or half written, is of its own project.
                .id(changes.directoryURL)
                .onChange(of: changes.directoryURL) {
                    folded = []
                    origin = nil
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func page(_ section: GitSection) -> some View {
        switch section {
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
