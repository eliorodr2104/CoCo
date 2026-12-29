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

    /// What the last glance put away and where that was, the file that came for it, and the one that was shown before,
    /// until another one is opened.
    @ObservationIgnored
    private var displaced: (document: EditorDocument, place: Int, by: EditorDocument.ID, shown: EditorDocument.ID?)?

    /// The files that were opened last, the newest first.
    private(set) var recents: [ProjectFile] = []

    /// Where to begin in the project, whether it was opened before or not.
    private var entries: [ProjectFile] = []

    /// With fewer recent files than this there are others to go with them.
    private static let enoughRecents = 6

    /// What to open while there are few recent files, none of them among those.
    var suggestions: [ProjectFile] {
        guard recents.count < Self.enoughRecents else { return [] }

        return Array(entries.filter { !recents.contains($0) }.prefix(RecentFilesStore.limit - recents.count))
    }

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
    /// A transient one comes for the transient one before it, and stays only once something is done with it or
    /// it is asked for again for good. A file that has a tab already is shown there, whichever kind that is.
    ///
    /// The tree goes to it, but not to one that was clicked there: what is under the pointer is to stay for a second click.
    func open(_ url: URL, line: Int? = nil, column: Int? = nil, isTransient: Bool = false, revealsInTree: Bool = true) {
        displaced = nil
        let path = url.standardizedFileURL.path(percentEncoded: false)
        if let tab = tabs.first(where: { $0.file?.path == path || $0.url == url }) {
            if !isTransient { keep(tab.id) }
            show(tab, line: line, column: column, revealsInTree: revealsInTree)
            guard case .failed = tab.phase else {
                Task { await noteRecent(tab) }
                return
            }

            // It may be there by now.
            Task {
                await tab.open()
                if revealsInTree { revealInTree(tab) }
                await noteRecent(tab)
            }
            return
        }

        let document = EditorDocument(url: url, folder: folder, files: files, comments: comments)
        let id       = document.id
        document.activeAgent = { [weak self] in self?.activeAgent() }
        document.onWork      = { [weak self] in self?.keep(id) }
        document.search.last = lastSearch
        // Always beside the tab that is shown, so that a second click finds it where it is to stay.
        var index = tabs.firstIndex { $0.id == activeID }.map { $0 + 1 } ?? tabs.count
        // What is not in its file yet is never put away unasked.
        if isTransient, let place = tabs.firstIndex(where: { $0.id == transientID && !$0.isUnsaved }) {
            let last  = tabs.remove(at: place)
            displaced = (last, place, id, activeID)
            if place < index { index -= 1 }
            // In the very same place it is the same tab, whose name changes.
            if place == index { document.slot = last.slot }
        }
        tabs.insert(document, at: index)
        if isTransient { transientID = id }
        show(document, line: line, column: column, revealsInTree: revealsInTree)
        Task {
            await document.open()
            await noteRecent(document)
            // Another one may have taken its place by now.
            guard tabs.contains(where: { $0 === document }) else { return }

            // It may be open by another name of it, which is only known now.
            guard let file = document.file, let twin = tabs.first(where: { $0 !== document && $0.file == file }) else {
                if revealsInTree { revealInTree(document) }
                return
            }

            if transientID != document.id { keep(twin.id) }
            if activeID == document.id { show(twin, line: line, column: column, revealsInTree: revealsInTree) }
            remove(document.id)
        }
    }

    /// Gives a file that was just glanced at a tab of its own, and brings the one it came for back to its place.
    ///
    /// The first of two clicks is a glance, as nobody knows yet that there is a second.
    func separateGlance(at url: URL) {
        guard let displaced, let index = tabs.firstIndex(where: { $0.id == displaced.by && $0.url == url }) else { return }

        let document = tabs.remove(at: index)
        let place    = min(displaced.place, tabs.count)
        if document.slot == displaced.document.slot { document.slot = UUID() }
        tabs.insert(displaced.document, at: place)
        // As if it had been opened for good at once.
        tabs.insert(document, at: (tabs.firstIndex { $0.id == displaced.shown } ?? place) + 1)
        transientID    = displaced.document.id
        self.displaced = nil
    }

    /// Looks again for the files that were opened last: one may be gone by now.
    func loadRecents() async {
        let found = await recentFiles.files(in: folder)
        if recents != found { recents = found }
    }

    /// Looks again for all there is to open without searching for it. What was known stays until then.
    func loadOffers() async {
        await loadRecents()
        guard recents.count < Self.enoughRecents else { return }

        // Enough of them for those that are recent to be left out.
        let found = await FileTreeReader.suggestions(in: folder, limit: RecentFilesStore.limit + Self.enoughRecents)
        if entries != found { entries = found }
    }

    private func noteRecent(_ document: EditorDocument) async {
        guard document.phase == .open, let file = document.file else { return }

        await recentFiles.note(file)
        await loadRecents()
    }

    private func show(_ document: EditorDocument, line: Int?, column: Int?, revealsInTree: Bool) {
        activeID = document.id
        if let line { document.reveal(line: line, column: column) }
        document.takeKeyboard()
        if revealsInTree { revealInTree(document) }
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
