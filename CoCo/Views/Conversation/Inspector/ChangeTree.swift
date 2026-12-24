#if os(macOS)
import SwiftUI

/// The project's checkouts on one trunk: the one of this chat with its changed files, by folder where that helps, and
/// the other worktrees after them.
struct ChangeTree: View {

    static let margin: CGFloat = 18
    private static let headHeight  : CGFloat = 32
    private static let folderHeight: CGFloat = 28

    let changes      : GitChangesViewModel
    let maximumHeight: CGFloat
    let onShow       : (_ words: @escaping () -> QuoteOrigin?) -> Void
    let onOpen       : (URL) -> Void
    let onReveal     : (URL) -> Void

    /// Folders whose files are put away.
    @State
    private var folded: Set<String> = []

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    checkout
                    ForEach(changes.groups) { group in
                        if let folder = group.folder { row(of: group, named: folder) }
                        if !folded.contains(group.id) {
                            ForEach(group.files) { file in
                                row(of: file, showsFolder: group.folder == nil)
                                    .id(file.path)
                            }
                        }
                    }
                    if let note = changes.emptyNote { leaf(note) }
                    ForEach(others) { worktree in
                        row(of: worktree)
                    }
                }
                .padding(.horizontal, Self.margin)
                .padding(.bottom, 10)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(height, maximumHeight), alignment: .top)
            // Also when it was chosen over the composer.
            .onChange(of: changes.selectedPath) { _, path in
                if let path { withAnimation(reducesMotion ? nil : .easeOut(duration: 0.22)) { scroll.scrollTo(path) } }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Changed files")
    }

    /// Every row has a height of its own, so the whole does without laying them out.
    private var height: CGFloat {
        let files = changes.groups.reduce(0) { height, group in
            height + (group.folder == nil ? 0 : Self.folderHeight)
                + (folded.contains(group.id) ? 0 : CGFloat(group.files.count) * ChangeFileRow.height)
        }
        return Self.headHeight * CGFloat(1 + others.count) + files + (changes.emptyNote == nil ? 0 : ChangeFileRow.height) + 10
    }

    /// The other places the project is checked out in.
    private var others: [GitWorktree] {
        let root = changes.workspace?.rootURL.standardizedFileURL.path(percentEncoded: false)
        return changes.worktrees.filter { !$0.isBare && $0.path.standardizedFileURL.path(percentEncoded: false) != root }
    }

    // MARK: Checkouts

    private var checkout: some View {
        let reviewed = changes.reviewedCount

        return node(isHere: true) {
            Text(changes.headerBranchTitle)
                .font(.system(size: 13, weight: .semibold))
                .truncationMode(.middle)
            Spacer(minLength: 8)
            if reviewed > 0 {
                Text("\(reviewed) of \(changes.files.count) reviewed")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .contextMenu {
            Button("Refresh", action: changes.refresh)
            if let root = changes.workspace?.rootURL {
                Button("Reveal in Finder") { onReveal(root) }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func row(of worktree: GitWorktree) -> some View {
        let path = worktree.path.path(percentEncoded: false)

        return node(isHere: false) {
            Text(worktree.branchName ?? worktree.headCommit.map { String($0.prefix(7)) } ?? "No branch")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .truncationMode(.middle)
                .layoutPriority(1)
            Text((path as NSString).abbreviatingWithTildeInPath)
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .truncationMode(.head)
            if worktree.isLocked {
                Image(systemName: "lock")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Locked")
            }
            Spacer(minLength: 0)
        }
        .help(path)
        .contextMenu {
            Button("Reveal in Finder") { onReveal(worktree.path) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Worktree")
    }

    /// A checkout is where the trunk has a knot: full for this one, hollow for the others.
    private func node(isHere: Bool, @ViewBuilder words: () -> some View) -> some View {
        HStack(spacing: TreeRail.gap) {
            Circle()
                .strokeBorder(.secondary, lineWidth: isHere ? 3.5 : 1.5)
                .frame(width: 7, height: 7)
                .frame(width: TreeRail.width)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 6, content: words)
        }
        .lineLimit(1)
        .frame(height: Self.headHeight)
        .contentShape(Rectangle())
    }

    // MARK: Files

    private func leaf(_ words: String) -> some View {
        HStack(spacing: 0) {
            TreeRail(reach: .none, isLast: others.isEmpty)
            Text(words)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(height: ChangeFileRow.height)
    }

    private func row(of group: GitChangeGroup, named folder: String) -> some View {
        let isFolded = folded.contains(group.id)

        return HStack(spacing: 0) {
            // Put away, it is what is chosen in it.
            TreeRail(reach: isFolded && group.files.contains { $0.path == changes.selectedPath } ? .chosen : .none)
            Text(folder)
                .foregroundStyle(.secondary)
                .truncationMode(.head)
            Image(systemName: "chevron.right")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.tertiary)
                .rotationEffect(.degrees(isFolded ? 0 : 90))
                .padding(.leading, 5)
            Spacer(minLength: 8)
            if isFolded {
                LineCounts(additions: group.additions, deletions: group.deletions)
            }
        }
        .font(.system(size: 11, weight: .medium))
        .lineLimit(1)
        .frame(height: Self.folderHeight)
        .contentShape(Rectangle())
        .onTapGesture { fold(group) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(folder)
        .accessibilityValue(isFolded ? "Collapsed" : "Expanded")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { fold(group) }
    }

    private func fold(_ group: GitChangeGroup) {
        withAnimation(reducesMotion ? nil : .easeOut(duration: 0.16)) {
            if folded.remove(group.id) == nil { folded.insert(group.id) }
        }
    }

    private func row(of file: GitFileChange, showsFolder: Bool) -> some View {
        ChangeFileRow(
            change     : file,
            showsFolder: showsFolder,
            isChosen   : file.path == changes.selectedPath,
            isReviewed : changes.isReviewed(file),
            progress   : changes.progress(of: file),
            isLast     : others.isEmpty && file.path == changes.files.last?.path,
            onChoose   : { changes.select(file) },
            onShow     : onShow
        )
        .contextMenu { menu(for: file) }
    }

    @ViewBuilder
    private func menu(for change: GitFileChange) -> some View {
        Button(changes.isReviewed(change) ? "Mark as Not Reviewed" : "Mark as Reviewed") {
            changes.toggleReviewed(change)
        }
        if let file = changes.url(of: change) {
            Divider()
            Button("Open") { onOpen(file) }
                .disabled(change.status == .deleted)
            Button("Reveal in Finder") { onReveal(file) }
                .disabled(change.status == .deleted)
            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(file.path(percentEncoded: false), forType: .string)
            }
        }
    }
}
#endif
