#if os(macOS)
import SwiftUI

/// The chat's name, which a double click turns into a field, over where its project stands in Git. A project with no
/// folder has nothing to stand on, and offers to choose one.
struct ChatTitle: View {

    /// Between the sidebar's edge, or the window's buttons, and the words.
    static let leading : CGFloat = 14
    static let trailing: CGFloat = 6

    let title    : String
    let project  : String
    let git      : GitSummary?
    /// Whose width is read here and not in the shell, which would be laid out again with it.
    let toolbar  : ChatToolbarModel
    /// Nil for a chat not begun yet, which has no name to change.
    let onRename : ((String) -> Void)?
    /// Nil once the project has its folder.
    let onChooseFolder: (() -> Void)?
    let onOpenGit: (_ words: @escaping () -> QuoteOrigin?) -> Void

    @State
    private var isRenaming = false

    var body: some View {
        CappedWidth(width: toolbar.titleWidth) {
            VStack(alignment: .leading, spacing: 1) {
                if let onRename, isRenaming {
                    ChatTitleField(title: title) { name in
                        isRenaming = false
                        if let name { onRename(name) }
                    }
                } else if onRename == nil {
                    name
                } else {
                    name
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { isRenaming = true }
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") { isRenaming = true }
                                .menuIcons()
                        }
                        .accessibilityAction(named: "Rename") { isRenaming = true }
                }

                // What matters least goes first when there is no room.
                ViewThatFits(in: .horizontal) {
                    place(showsProject: true, showsLines: true)
                    place(showsProject: true, showsLines: false)
                    place(showsProject: false, showsLines: false)
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
        }
        .padding(.leading, Self.leading)
        .padding(.trailing, Self.trailing)
    }

    private var name: some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .truncationMode(.tail)
            .help(title)
            .accessibilityAddTraits(.isHeader)
    }

    private func place(showsProject: Bool, showsLines: Bool) -> some View {
        HStack(spacing: 4) {
            if showsProject || git == nil {
                Text(project)
            }
            if let git {
                if showsProject {
                    Text("·")
                }
                BranchButton(git: git, showsLines: showsLines, action: onOpenGit)
            } else if let onChooseFolder {
                if showsProject {
                    Text("·")
                }
                Button("Choose folder…", action: onChooseFolder)
                    .buttonStyle(.plain)
                    .foregroundStyle(.primary)
                    .pointerStyle(.link)
                    .help("\(project) has no folder yet. Its branch and changes show once it has one")
            }
        }
        .lineLimit(1)
    }
}
#endif
