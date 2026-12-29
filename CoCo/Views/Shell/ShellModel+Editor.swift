#if os(macOS)
import AppKit
import UniformTypeIdentifiers

extension ShellModel {

    /// What the middle of the window has beside it, as a tab of `Details`: the chat while the files are there, or the file
    /// that is looked at while the chat is.
    var besideTab: InspectorTab? {
        switch editor.mode {
        case .files: .chat
        case .chat : editor.preview == nil ? nil : .file
        }
    }

    /// Whether `Details` show that, and not one of their own tabs.
    var showsBeside: Bool {
        get { editor.showsBeside }
        set {
            editor.showsBeside = newValue
            guard !newValue else { return }

            // They have something of their own to be open for.
            areDetailsForBeside = false
            // It goes out of sight with the composer it is over.
            if editor.mode == .files { diffCard.close() }
        }
    }

    // MARK: Chat and files

    /// Goes to the files or back to the chat. Nothing of the chat is begun again: it is the same one, in another place of
    /// the window. Typing goes on where it was, and never into a file nobody asked for.
    func go(to mode: WorkspaceMode) {
        guard mode != editor.mode else { return }

        switch mode {
        case .files:
            editor.mode = .files
            openDetailsForBeside()
            editor.showsBeside = true
        case .chat:
            let field     = conversation.field.view?.textView
            let wasInFile = editor.session?.active?.hasKeyboard == true
            // As it is once `Details` were put away with the chat in them.
            let isFree    = field?.window.map { $0.firstResponder === $0 } == true
            let isAlone   = areDetailsForBeside && editor.preview == nil
            editor.mode   = .chat
            if isAlone { showsDetails = false }
            if wasInFile || isFree { field?.takeFocus() }
            Task { await editor.save() }
        }
    }

    /// Whether the chat is on screen: always in the middle, and beside the files while `Details` show it.
    var isChatShown: Bool { editor.mode == .chat || showsDetails && editor.showsBeside }

    /// Brings the chat back beside the files, if it is out of sight there.
    func revealChat() {
        guard editor.mode == .files else { return }

        showsDetails = true
        showsBeside  = true
    }

    /// Shows a comment on some lines in the chat it is in, or what was answered to it.
    func show(_ comment: CodeComment) {
        guard let chat = comment.conversationID, let message = comment.messageID else { return }

        if conversation.conversationID != chat {
            sidebar.selectThread(chat)
            openSelectedThread()
        }
        revealChat()
        conversation.transcript.revealQuoted(message)
    }

    /// Has the next words go to the chat, wherever it is.
    func focusComposer() {
        revealChat()
        if let field = conversation.field.view?.textView, field.window == nil {
            // It is not told of a request before it is on screen.
            field.takeFocus()
        } else {
            conversation.composer.requestFocus()
        }
    }

    /// The changes over the composer opened or closed. Beside the files the chat comes on screen for them, and the tab they
    /// were opened from does after them.
    func followDiffCard(isOpen: Bool) {
        guard editor.mode == .files else { return }

        if isOpen {
            returnsToChanges = showsDetails && !showsBeside
            revealChat()
        } else if returnsToChanges {
            returnsToChanges = false
            showsBeside      = false
        }
    }

    private func openDetailsForBeside() {
        guard !showsDetails else { return }

        showsDetails        = true
        areDetailsForBeside = true
    }

    // MARK: Files

    /// A link to a file in the chat: it opens in the editor while the files are on screen, and beside the chat while they
    /// are not. False leaves it to its own app: a picture, a film, and any file while there is no project.
    func openLink(
        to file: URL,
        line   : Int?,
        column : Int?
    ) -> Bool {
        guard terminalScope.workspaceURL != nil, !Self.hasOwnApp(file) else { return false }

        Task {
            guard await !Self.isFolder(file) else {
                workspace.open(file)
                return
            }

            if editor.mode == .files {
                openInEditor(file, line: line, column: column)
            } else {
                look(at: file, line: line)
            }
        }
        return true
    }

    /// Shows a file beside the chat, only to be read.
    func look(at file: URL, line: Int? = nil) {
        guard let folder = terminalScope.workspaceURL else { return }

        returnsToComposer = conversation.field.view?.textView.hasFocus == true
        openDetailsForBeside()
        editor.look(at: file, line: line, in: folder)
    }

    /// Puts the file that is looked at away. The keyboard goes back to where it was in the chat, if the file had it.
    func closePreview() {
        guard let preview = editor.preview else { return }

        // What says why there is no text has it in its place.
        let hadKeyboard = preview.hasKeyboard || preview.surface == nil
        editor.closePreview()
        if areDetailsForBeside, editor.mode == .chat { showsDetails = false }
        guard hadKeyboard else { return }

        if returnsToComposer {
            conversation.field.view?.textView.takeFocus()
        } else {
            conversation.transcript.takeKeyboard()
        }
    }

    /// Goes from the file that is looked at to the same line of it in the editor.
    func editPreview() {
        guard let preview = editor.preview else { return }

        openInEditor(preview.url, line: editor.previewLine)
    }

    /// Opens a file in the editor, which comes on screen for it.
    func openInEditor(
        _ file       : URL,
        line         : Int? = nil,
        column       : Int? = nil,
        isTransient  : Bool = false,
        revealsInTree: Bool = true
    ) {
        guard let folder = terminalScope.workspaceURL else { return }

        editor.show(folder)
        editor.session?.open(file, line: line, column: column, isTransient: isTransient, revealsInTree: revealsInTree)
        editor.closePreview()
        go(to: .files)
    }

    /// Opens the file that is first among those the sidebar found.
    func openFoundFile() {
        guard let file = editor.session?.tree.results?.first else { return }

        openInEditor(URL(filePath: file.node.path))
    }

    /// The agent at work in a folder: nil for none, and for more than one.
    func agent(in folder: URL) -> ModelProvider? {
        let agents = Set(
            sidebar.projects
                .filter { $0.folderURL == folder }
                .flatMap(\.threads)
                .filter { $0.status == .working }
                .compactMap(\.provider)
        )
        return agents.count == 1 ? agents.first : nil
    }

    /// Whether a file has nothing to read in it, by its name: a picture, a film, a PDF or an archive.
    private static func hasOwnApp(_ file: URL) -> Bool {
        // The system takes TypeScript for films.
        guard !["ts", "mts"].contains(file.pathExtension.lowercased()),
              let type = UTType(filenameExtension: file.pathExtension), !type.conforms(to: .text) else { return false }

        return [UTType.image, .audiovisualContent, .pdf, .archive].contains(where: type.conforms)
    }

    /// Off the main thread: a file can be on a disk that takes its time.
    @concurrent
    private nonisolated static func isFolder(_ url: URL) async -> Bool {
        WorkspaceStatus.evaluate(url)?.isAvailable == true
    }
}
#endif
