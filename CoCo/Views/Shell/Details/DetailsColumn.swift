#if os(macOS)
import SwiftUI

/// `Details` for what is in the middle of the window. A file that is looked at comes and goes in a body of its own: in the
/// window's, it would build the sidebar, the chat and the composer again.
struct DetailsColumn: View {

    @Bindable
    var model: ShellModel

    /// The chat, for when the project's files have its place.
    let chat          : AnyView
    /// Links a project to its folder.
    let onChooseFolder: (UUID) -> Void
    /// Opens a worktree as a project, with a new chat.
    let onOpenWorktree: (URL) -> Void

    private var terminals: TerminalWorkspaceModel { model.terminals }

    var body: some View { inspector }

    var inspector: ChatInspector {
        ChatInspector(
            changes           : model.shownChanges,
            card              : model.diffCard,
            onOpen            : { model.workspace.open($0) },
            onReveal          : { model.workspace.reveal($0) },
            onOpenWorktree    : onOpenWorktree,
            isInUse           : model.isInUse,
            onChooseFolder    : model.activeProject.map { project in { onChooseFolder(project.id) } },
            onOpenInEditor    : model.terminalScope.workspaceURL == nil ? nil : { model.openInEditor($0) },
            beside            : beside,
            showsBeside       : $model.showsBeside,
            isPresented       : $model.showsDetails,
            shownWidth        : { [toolbar = model.toolbar] in toolbar.detailsWidth },
            dockedTerminals   : model.showsSample ? [] : terminals.dockedSessions(in: model.terminalScope),
            selectedTerminalID: $model.selectedTerminalID,
            terminals         : terminals,
            terminalScope     : model.terminalScope,
            onNewTerminal     : model.showsSample ? nil : { model.openNewTerminal() },
            onCloseTerminal   : { id in Task { await terminals.terminateSession(id) } },
            link              : model.detailsLink
        )
    }

    private var beside: InspectorBeside? {
        switch model.editor.mode {
        case .files:
            // Never without it while the files are in the middle.
            InspectorBeside(tab: .chat, name: "Main Chat", help: "The chat, beside your files", content: chat, onClose: nil)
        case .chat:
            model.editor.preview.map { file in
                InspectorBeside(
                    tab          : .file,
                    name         : file.name,
                    help         : file.file?.relativePath ?? file.name,
                    fileExtension: file.url.pathExtension,
                    content      : AnyView(
                        FilePreview(
                            document: file,
                            line    : model.editor.previewLine,
                            onEdit  : model.editPreview,
                            onOpen  : { model.workspace.open($0) },
                            onClose : model.closePreview
                        )
                        .id(file.id)
                    ),
                    onClose      : model.closePreview
                )
            }
        }
    }
}
#endif
