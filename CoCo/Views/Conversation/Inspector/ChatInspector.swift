#if os(macOS)
import SwiftUI

/// `Details`, the column beside a chat: what changed in its project, as a tree, and the lines of the file chosen in
/// it. The chat stays the place to read them at length, in the glass over the composer.
struct ChatInspector: View {

    static let width: CGFloat = 340

    let changes : GitChangesViewModel
    let pieces  : PieceFlight
    /// Opens the changes over the composer, from the words that were pressed.
    let onShow  : (_ words: @escaping () -> QuoteOrigin?) -> Void
    let onOpen  : (URL) -> Void
    let onReveal: (URL) -> Void
    /// Links the project to its folder; nil when there is no project.
    let onChooseFolder: (() -> Void)?

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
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
                GeometryReader { column in
                    VStack(alignment: .leading, spacing: 0) {
                        ComparisonWords(model: changes)
                            .padding(.horizontal, ChangeTree.margin)
                            .padding(.top, 8)
                            .padding(.bottom, 12)

                        ChangeTree(
                            changes      : changes,
                            // Half of the column at most, when there are lines to read under it.
                            maximumHeight: changes.selected == nil ? .infinity : max(180, column.size.height * 0.45),
                            onShow       : onShow,
                            onOpen       : onOpen,
                            onReveal     : onReveal
                        )

                        if let file = changes.selected {
                            ChangePreview(
                                changes: changes,
                                file   : file,
                                pieces : pieces,
                                onShow : onShow
                            )
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(theme.groundColorName))
    }
}
#endif
