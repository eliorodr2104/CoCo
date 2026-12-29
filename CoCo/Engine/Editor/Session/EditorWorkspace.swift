#if os(macOS)
import Foundation
import Observation

/// The files of the window: whether it is for them or for the chat, the project they are of, and the one that is looked
/// at beside the chat.
@Observable
@MainActor
final class EditorWorkspace {

    var mode = WorkspaceMode.chat {
        didSet { if mode != oldValue { visit += 1 } }
    }

    /// Another one each time the window goes from one to the other.
    private(set) var visit = 0

    /// Whether `Details` show what is beside the middle of the window, and not one of their own tabs: the chat, while the
    /// files are in the middle, or the file that is looked at, while the chat is. Each mode remembers its own.
    var showsBeside: Bool {
        get { mode == .files ? showsChat : showsPreview }
        set {
            if mode == .files { showsChat = newValue } else { showsPreview = newValue }
        }
    }

    private var showsChat    = true
    private var showsPreview = false

    /// The project on screen; nil when it has no folder.
    private(set) var session: EditorSession?

    /// A file that is looked at beside the chat, without opening the editor.
    private(set) var preview: EditorDocument?

    /// Which place in the file was asked for, to go to the same one in the editor.
    private(set) var previewLine: Int?

    /// Of every project that was on screen, by its folder.
    private var sessions: [String: EditorSession] = [:]

    /// The agent at work in a project's folder, when one is.
    @ObservationIgnored
    var activeAgent: (URL) -> ModelProvider? = { _ in nil }

    /// What was said of the files' lines, for them to show.
    @ObservationIgnored
    var comments: CodeComments?

    /// Known until the app quits, unless there is a file for them.
    @ObservationIgnored
    var recentFiles = RecentFilesStore(fileURL: nil)

    /// Where the last search of each project is kept. Known until the app quits, unless there are some.
    @ObservationIgnored
    var defaults: UserDefaults?

    let files: EditorFileStore

    init(files: EditorFileStore) {
        self.files = files
    }

    /// Goes to the project of `folder`, as it was left.
    func show(_ folder: URL?) {
        guard session?.folder != folder else { return }

        guard let folder else {
            session = nil
            return
        }

        let key = Self.key(of: folder)
        if let known = sessions[key] {
            session = known
            return
        }

        let new = EditorSession(folder: folder, files: files, comments: comments, recentFiles: recentFiles, defaults: defaults)
        new.activeAgent = { [weak self] in self?.activeAgent(folder) }
        sessions[key] = new
        session       = new
        // Before the files are gone to: a list that comes later has its glass grow while the window changes.
        Task { await new.loadOffers() }
    }

    private static func key(of folder: URL) -> String { folder.standardizedFileURL.path(percentEncoded: false) }

    /// Has a look at a file, on a line counted from 1 if there is one.
    func look(at url: URL, line: Int?, in folder: URL) {
        previewLine  = line
        showsPreview = true
        if let preview, preview.url == url, preview.phase == .open {
            if let line { preview.reveal(line: line) }
            preview.takeKeyboard()
            return
        }

        let document = EditorDocument(url: url, folder: folder, files: files, isPreview: true)
        document.search.last = sessions[Self.key(of: folder)]?.lastSearch
        if let line { document.reveal(line: line) }
        document.takeKeyboard()
        preview = document
        Task { await document.open() }
    }

    func closePreview() {
        preview      = nil
        previewLine  = nil
        showsPreview = false
    }

    /// Every file with something that is not on disk yet, in any project.
    var unsaved: [EditorDocument] { sessions.values.flatMap(\.unsaved) }

    /// Writes whatever is not in the files yet, in every project.
    func save() async {
        for session in sessions.values { await session.save() }
    }
}
#endif
