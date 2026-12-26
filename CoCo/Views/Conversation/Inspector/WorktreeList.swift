#if os(macOS)
import SwiftUI

/// Every folder the repository is checked out in, on one trunk from its own, and what can be done with them. Nothing
/// is removed without a question, nor when it would take work that is not committed with it.
struct WorktreeList: View {

    let changes  : GitChangesViewModel
    /// The commit a new worktree was asked for from, among the commits.
    @Binding
    var origin   : GitHistory.Commit?
    /// Opens a worktree as a project with a chat of its own.
    let onOpen   : (URL) -> Void
    let onReveal : (URL) -> Void
    /// Whether a chat or a terminal of this app is working in a folder.
    let isInUse  : (URL) -> Bool

    @State
    private var isAdding = false

    @State
    private var pointed: GitWorktree.ID?

    /// The one that is about to be removed, once the person says so.
    @State
    private var leaving: GitWorktree?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let checkouts = changes.checkouts

        ScrollView {
            // Left loose in the scroll view, the footer is laid over the middle of the rows inside `Details`.
            VStack(spacing: 8) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(checkouts.enumerated()), id: \.element.id) { index, worktree in
                        WorktreeRow(
                            worktree : worktree,
                            state    : changes.worktreeStates[worktree.id],
                            rail     : index == 0 ? .head(hasMore: checkouts.count > 1) : .leaf(isLast: index == checkouts.count - 1),
                            isHere   : changes.isHere(worktree),
                            isPointed: pointed == worktree.id,
                            obstacle : obstacle(to: worktree),
                            onOpen   : { onOpen(worktree.path) },
                            onReveal : { onReveal(worktree.path) },
                            onRemove : { leaving = worktree }
                        )
                        .onHover { isOver in
                            if isOver { pointed = worktree.id } else if pointed == worktree.id { pointed = nil }
                        }
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let index = checkouts.firstIndex(where: { $0.id == pointed }), index > 0 {
                        TreeLight(
                            place: TreePlace(fork: WorktreeRow.middle, radius: TreePath.head, row: CGFloat(index) * WorktreeRow.height + WorktreeRow.middle),
                            color: .primary.opacity(0.55),
                            glows: false
                        )
                    }
                }
                .padding(.horizontal, ChangeTree.margin)

                footer
                    .padding(.horizontal, ChangeTree.margin)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Worktrees")
        .onAppear { if origin != nil { isAdding = true } }
        .alert(
            leaving.map { "Remove the worktree “\($0.path.lastPathComponent)”?" } ?? "",
            isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }),
            presenting : leaving
        ) { worktree in
            Button("Remove Worktree", role: .destructive) {
                // A chat may have begun in it while the question was open.
                guard obstacle(to: worktree) == nil else { return }

                Task { await changes.remove(worktree) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { worktree in
            Text(warning(of: worktree))
        }
    }

    /// Why it can not be removed; nil when it can.
    private func obstacle(to worktree: GitWorktree) -> String? {
        if worktree.isPrimary          { return "The repository itself is here" }
        if changes.isHere(worktree)    { return "This chat is in it" }
        if worktree.isLocked           { return "It is locked. Unlock it in Git first" }
        if changes.isChangingWorktrees { return "Another worktree is being changed" }
        if isInUse(worktree.path)      { return "A chat or a terminal is working in it" }
        switch changes.worktreeStates[worktree.id] {
        case .found(let git) where git.isDirty:
            return git.files == 1 ? "1 file in it is not committed" : "\(git.files) files in it are not committed"
        case .found, .missing: return nil
        case .unreadable:      return "Git can’t read it"
        case nil:              return "Still looking at it"
        }
    }

    private func warning(of worktree: GitWorktree) -> String {
        let path = (worktree.path.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
        if changes.worktreeStates[worktree.id] == .missing {
            return "Its folder \(path) is gone already. Git forgets it, and keeps its branch."
        }
        let kept = worktree.branchName.map { "The branch “\($0)” and its commits stay in the repository." }
            ?? "It is on no branch: commits made in it that no branch has can be lost."
        return "The folder \(path) is deleted from the disk, with the files Git ignores in it, such as builds and local settings. \(kept)"
    }

    // MARK: New

    @ViewBuilder
    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let error = changes.worktreeError {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    Spacer(minLength: 0)
                    GlyphButton(symbol: "xmark", label: "Dismiss", help: "Dismiss", action: changes.dismissWorktreeError)
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            }
            if isAdding {
                NewWorktreeForm(changes: changes, origin: origin) { show(false) }
                    .transition(.opacity)
            } else if !changes.bases.isEmpty {
                Button { show(true) } label: {
                    Label("New Worktree…", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .disabled(changes.isChangingWorktrees)
                .help("Check out a new branch in a folder of its own, beside this one")
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func show(_ isAdding: Bool) {
        withAnimation(reducesMotion ? nil : .smooth(duration: 0.24)) { self.isAdding = isAdding }
        if !isAdding { origin = nil }
    }
}
#endif
