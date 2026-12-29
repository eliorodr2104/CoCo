#if os(macOS)
import SwiftUI

/// A worktree: its branch, where it is and how it stands under each other, and its buttons apart from them.
struct WorktreeRow: View {

    static let height: CGFloat = 78
    /// How far down it its branch is named, which its place in the tree is level with.
    static let middle: CGFloat = 17

    let worktree : GitWorktree
    /// Nil until it was looked at.
    let state    : GitWorktreeState?
    let rail     : TreeRail.Kind
    /// The chat on screen is in it.
    let isHere   : Bool
    let isPointed: Bool
    /// Why it can not be removed; nil when it can.
    let obstacle : String?
    let onOpen   : () -> Void
    let onReveal : () -> Void
    let onRemove : () -> Void

    var body: some View {
        let path = worktree.path.path(percentEncoded: false)

        HStack(spacing: 0) {
            TreeRail(kind: rail, middle: Self.middle)

            VStack(alignment: .leading, spacing: 0) {
                Text(branch)
                    .font(.system(size: 13, weight: isHere ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .truncationMode(.middle)
                    .frame(height: 2 * Self.middle)
                Text((path as NSString).abbreviatingWithTildeInPath)
                    .truncationMode(.head)
                HStack(spacing: 10) {
                    words
                    if worktree.isLocked { WorktreeMark(kind: .locked) }
                }
                .padding(.top, 5)
                Spacer(minLength: 0)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)

            Spacer(minLength: 16)

            HStack(spacing: 10) {
                if isHere {
                    Text("This chat")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else {
                    GlyphButton(symbol: "plus.bubble", label: "New chat in \(branch)", help: "Open it as a project, with a new chat", isRound: true, action: onOpen)
                        .disabled(state == .missing)
                    if !worktree.isPrimary {
                        GlyphButton(symbol: "trash", label: "Remove \(branch)", help: obstacle ?? "Remove this worktree…", isRound: true, action: onRemove)
                            .disabled(obstacle != nil)
                    }
                }
            }
            .fixedSize()
        }
        .frame(height: Self.height)
        .contentShape(Rectangle())
        .help(path)
        .contextMenu {
            Group {
                if !isHere {
                    Button("New Chat Here", systemImage: "plus.bubble", action: onOpen)
                        .disabled(state == .missing)
                }
                Button("Reveal in Finder", systemImage: "folder", action: onReveal)
                    .disabled(state == .missing)
                Button("Copy Path", systemImage: "document.on.document") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(path, forType: .string)
                }
                if !worktree.isPrimary {
                    Divider()
                    Button("Remove Worktree…", systemImage: "trash", role: .destructive, action: onRemove)
                        .disabled(obstacle != nil)
                }
            }
            .menuIcons()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(branch)
    }

    private var branch: String {
        worktree.branchName ?? worktree.headCommit.map { "Detached at \($0.prefix(7))" } ?? "No branch"
    }

    @ViewBuilder
    private var words: some View {
        switch state {
        case .found(let git) where git.countsLines: LineCounts(additions: git.additions, deletions: git.deletions)
        case .found(let git) where git.isDirty:     Text(git.files == 1 ? "1 file" : "\(git.files) files")
        case .found:                                WorktreeMark(kind: .clean)
        case .missing:                              WorktreeMark(kind: .missing)
        case .unreadable:                           WorktreeMark(kind: .unreadable)
        case nil:                                   Text(" ")
        }
    }
}
#endif
