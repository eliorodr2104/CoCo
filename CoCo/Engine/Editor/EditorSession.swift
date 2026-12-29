#if os(macOS)
import Foundation
import Observation

/// A project in the editor: the tree of its files and those that are open, each in a tab.
///
/// It is kept as long as the app runs, so going to another project and back finds it as it was left.
@Observable
@MainActor
final class EditorSession {

    let folder: URL
    let tree  : FileTreeModel

    private(set) var tabs    : [EditorDocument] = []
    private(set) var activeID: EditorDocument.ID?

    /// The tab whose place the next file that is only glanced at takes. It can be typed in like any other, and is an
    /// ordinary tab from then on.
    private(set) var transientID: EditorDocument.ID?

    /// What the last glance put out of its tab, and the file that has the tab now, until another one is opened.
    @ObservationIgnored
    private var displaced: (document: EditorDocument, by: EditorDocument.ID)?

    /// The files that were opened last, the newest first.
    private(set) var recents: [ProjectFile] = []

    /// A tab that is to be closed and has something the file has not, which the person is asked about.
    var leavingID: EditorDocument.ID?

    @ObservationIgnored
    var activeAgent: () -> ModelProvider? = { nil }

    private let files      : EditorFileStore
    private let comments   : CodeComments?
    private let recentFiles: RecentFilesStore
    /// The files have it in common.
    let lastSearch         : LastSearch

    init(
        folder     : URL,
        files      : EditorFileStore,
        comments   : CodeComments? = nil,
        recentFiles: RecentFilesStore = RecentFilesStore(fileURL: nil),
        defaults   : UserDefaults? = nil
    ) {
        self.folder      = folder
        self.files       = files
        self.comments    = comments
        self.recentFiles = recentFiles
        self.lastSearch  = LastSearch(folder: folder, defaults: defaults)
        self.tree        = FileTreeModel(folder: folder)
    }

    var active : EditorDocument? { document(activeID) }
    var leaving: EditorDocument? { document(leavingID) }

    /// Those with something in them that the file has not.
    var unsaved: [EditorDocument] { tabs.filter(\.isUnsaved) }

    private func document(_ id: EditorDocument.ID?) -> EditorDocument? {
        tabs.first { $0.id == id }
    }

    /// Who is at which of the open files, by where they are.
    var lights: [String: HunkGlow.Light] {
        tabs.reduce(into: [:]) { lights, tab in lights[tab.path] = tab.glow.latest }
    }

    /// Shows a file in its tab, or in a new one beside the tab that is shown, on a line counted from 1 if there is one,
    /// ready to be typed in.
    ///
    /// A transient one takes the place of the transient one before it, and stays only once something is done with it or
    /// it is asked for again for good. A file that has a tab already is shown there, whichever kind that is.
    func open(_ url: URL, line: Int? = nil, column: Int? = nil, isTransient: Bool = false) {
        displaced = nil
        let path = url.standardizedFileURL.path(percentEncoded: false)
        if let tab = tabs.first(where: { $0.file?.path == path || $0.url == url }) {
            if !isTransient { keep(tab.id) }
            show(tab, line: line, column: column)
            guard case .failed = tab.phase else {
                Task { await noteRecent(tab) }
                return
            }

            // It may be there by now.
            Task {
                await tab.open()
                revealInTree(tab)
                await noteRecent(tab)
            }
            return
        }

        let document = EditorDocument(url: url, folder: folder, files: files, comments: comments)
        let id       = document.id
        document.activeAgent = { [weak self] in self?.activeAgent() }
        document.onWork      = { [weak self] in self?.keep(id) }
        document.search.last = lastSearch
        // What is not in its file yet is never put away unasked.
        if isTransient, let place = tabs.firstIndex(where: { $0.id == transientID && !$0.isUnsaved }) {
            document.slot = tabs[place].slot
            displaced     = (tabs[place], id)
            tabs[place]   = document
        } else {
            tabs.insert(document, at: tabs.firstIndex { $0.id == activeID }.map { $0 + 1 } ?? tabs.count)
        }
        if isTransient { transientID = id }
        show(document, line: line, column: column)
        Task {
            await document.open()
            await noteRecent(document)
            // Another one may have taken its place by now.
            guard tabs.contains(where: { $0 === document }) else { return }

            // It may be open by another name of it, which is only known now.
            guard let file = document.file, let twin = tabs.first(where: { $0 !== document && $0.file == file }) else {
                return revealInTree(document)
            }

            if transientID != document.id { keep(twin.id) }
            if activeID == document.id { show(twin, line: line, column: column) }
            remove(document.id)
        }
    }

    /// Gives a file that was just glanced at a tab of its own, and its tab back to the one it took that from.
    ///
    /// The first of two clicks is a glance, as nobody knows yet that there is a second.
    func separateGlance(at url: URL) {
        guard let displaced, let place = tabs.firstIndex(where: { $0.id == displaced.by && $0.url == url }) else { return }

        tabs[place].slot = UUID()
        tabs.insert(displaced.document, at: place)
        transientID    = displaced.document.id
        self.displaced = nil
    }

    /// Looks again for the files that were opened last: one may be gone by now.
    func loadRecents() async {
        recents = await recentFiles.files(in: folder)
    }

    private func noteRecent(_ document: EditorDocument) async {
        guard document.phase == .open, let file = document.file else { return }

        await recentFiles.note(file)
        await loadRecents()
    }

    private func show(_ document: EditorDocument, line: Int?, column: Int?) {
        activeID = document.id
        if let line { document.reveal(line: line, column: column) }
        document.takeKeyboard()
        revealInTree(document)
    }

    private func revealInTree(_ document: EditorDocument) {
        guard let file = document.file else { return }

        Task { await tree.reveal(file.path) }
    }

    /// Has a transient tab stay.
    func keep(_ id: EditorDocument.ID) {
        if transientID == id { transientID = nil }
    }

    func choose(_ id: EditorDocument.ID) {
        guard let document = document(id) else { return }

        activeID = id
        document.takeKeyboard()
    }

    /// Closes a tab once what was typed in it is in the file. Where it can not be, the person is asked first.
    func close(_ id: EditorDocument.ID) async {
        guard let document = document(id) else { return }

        if document.isUnsaved { await document.save() }
        guard document.isUnsaved else { return remove(id) }

        activeID  = id
        leavingID = id
    }

    /// Closes a tab with what was typed in it, whatever is on disk.
    func discard(_ id: EditorDocument.ID) {
        leavingID = nil
        remove(id)
    }

    private func remove(_ id: EditorDocument.ID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }

        let hadKeyboard = tabs[index].hasKeyboard
        tabs.remove(at: index)
        if leavingID == id { leavingID = nil }
        keep(id)
        guard activeID == id else { return }

        // The one that takes its place under the pointer, or else the last.
        activeID = tabs.isEmpty ? nil : tabs[min(index, tabs.count - 1)].id
        if hadKeyboard { active?.takeKeyboard() }
    }

    /// Writes whatever is not in the files yet.
    func save() async {
        lastSearch.save()
        for document in unsaved { await document.save() }
    }
}
#endif
