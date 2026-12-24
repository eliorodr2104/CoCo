import Foundation
import Observation

/// What changed in the project's checkout, as `Details` and the diff over the composer both show it: they share
/// the comparison and the file. It only reads (`COCO-014`), and what is read last wins.
@Observable
@MainActor
final class GitChangesViewModel {

    /// The most that is read of a file Git does not know, which has no patch to show.
    nonisolated private static let newFileLimit = 512 * 1024
    /// The most that is read, and kept as lines, of all of them together.
    nonisolated private static let newFilesByteLimit = 16 * 1024 * 1024
    nonisolated private static let newFilesLineLimit = 100_000
    /// How far a file is looked into for what no text has, as Git does.
    nonisolated private static let binaryPeek = 8_000

    private struct Loaded: Sendable {

        let set    : GitChangeSet
        let groups : [GitChangeGroup]
        /// Every file, in the order they are listed.
        let files  : [GitFileChange]
        /// The changed lines of each file, by its path.
        let patches: [String: GitFilePatch]
        /// What tells one state of each hunk of those lines from another.
        let prints : [String: [Int]]
        let longest: Int
        /// Why a new file has no lines, by its path.
        let notes  : [String: String]
    }

    private enum NewFile {

        case lines(GitFilePatch, bytes: Int)
        case none(because: String)
    }

    /// Some lines as they were when they were reviewed. Changed since, they are to be looked at again.
    private struct Review: Hashable {

        let comparison: GitComparison
        let change    : GitFileChange.ID
        let hunk      : Int
    }

    private let service: any GitWorkspaceServing
    private var loadTask: Task<Void, Never>?
    private var loadGeneration: UInt64 = 0
    private var documentTask: Task<Void, Never>?

    private(set) var directoryURL: URL?
    private(set) var workspace: GitWorkspace?
    private(set) var worktrees: [GitWorktree] = []
    private(set) var isNotRepository = false
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private(set) var comparison: GitComparison = .uncommitted
    /// The branch others are compared with; nil offers no such comparison.
    private var mainBranch: String?
    private var loaded: [GitComparison: Loaded] = [:]

    /// The file that is shown. It stays when another comparison has it too.
    private(set) var selectedPath: String?
    /// Its lines, once they are ready; nil for one with none to show.
    private(set) var document: DiffDocument?
    // In memory only, for as long as the app runs, and each project's own.
    private var reviews: [URL: Set<Review>] = [:]
    private var written: [URL: [DiffNote]] = [:]

    init(service: any GitWorkspaceServing) {
        self.service = service
    }

    // MARK: What there is

    var comparisons: [GitComparison] {
        [.uncommitted, .staged] + (mainBranch.map { [.branch(base: $0)] } ?? [])
    }

    var changeSet: GitChangeSet? { loaded[comparison]?.set }

    var groups: [GitChangeGroup] { loaded[comparison]?.groups ?? [] }

    /// Every file, in the order they are listed.
    var files: [GitFileChange] { loaded[comparison]?.files ?? [] }

    /// How many files `comparison` has, once it is known.
    func count(of comparison: GitComparison) -> Int? {
        loaded[comparison]?.set.changes.count
    }

    var headerBranchTitle: String {
        guard let workspace else { return "No checkout" }
        if workspace.isUnborn {
            return workspace.branchName.map { "\($0) (unborn)" } ?? "Unborn branch"
        }
        if workspace.isDetached {
            return "Detached HEAD"
        }
        return workspace.branchName ?? "HEAD"
    }

    /// Where a file is on disk.
    func url(of change: GitFileChange) -> URL? {
        workspace?.rootURL.appending(path: change.path)
    }

    // MARK: The file shown

    var selected: GitFileChange? {
        files.first { $0.path == selectedPath }
    }

    /// The place of the file shown among all of them.
    var position: Int? {
        files.firstIndex { $0.path == selectedPath }
    }

    func select(_ change: GitFileChange) {
        guard change.path != selectedPath else { return }

        selectedPath = change.path
        prepareDocument()
    }

    /// Goes to the next file or the one before, and round from an end to the other.
    func step(by offset: Int) {
        let files = files
        guard files.count > 1 else { return }

        select(files[((position ?? 0) + offset + files.count) % files.count])
    }

    /// The most lines a file has here, which is how much room they are given; nil until it is known.
    var longestPatch: Int? { loaded[comparison]?.longest }

    /// Why the file shown has no lines.
    var note: String? {
        guard let selected, let changeSet, patch(of: selected) == nil else { return nil }

        if selected.isBinary { return "Not a text file, so there are no lines to show." }
        if let note = loaded[comparison]?.notes[selected.path] { return note }
        if changeSet.isTruncated { return "Too much changed to show this file here." }
        return selected.status == .renamed ? "Renamed, with no line changed." : "No line changed."
    }

    /// What there is to say in place of the files when there are none.
    var emptyNote: String? {
        if isNotRepository { return "This folder is not a Git repository." }
        if let errorMessage { return errorMessage }
        guard let changeSet, changeSet.changes.isEmpty else { return nil }

        return switch comparison {
        case .uncommitted:      "Nothing to commit on \(headerBranchTitle)."
        case .staged:           "Nothing is staged."
        case .branch(let base): "\(headerBranchTitle) is the same as \(base)."
        }
    }

    private func patch(of change: GitFileChange) -> GitFilePatch? {
        loaded[comparison]?.patches[change.path]
    }

    /// Keeps the lines as they are when nothing in them changed, and so the reader's place in them.
    private func prepareDocument() {
        documentTask?.cancel()
        guard let selected, let patch = patch(of: selected) else {
            document = nil
            return
        }

        documentTask = Task { [weak self] in
            let made = await Self.document(of: patch, path: selected.path)
            guard let self, !Task.isCancelled, made != self.document else { return }

            self.document = made
        }
    }

    // MARK: Reviewed

    private var marks: Set<Review> {
        get { directoryURL.flatMap { reviews[$0] } ?? [] }
        set { if let directoryURL { reviews[directoryURL] = newValue } }
    }

    /// One for each of the file's hunks, or for the file itself when it has no lines to show.
    private func reviews(of change: GitFileChange) -> [Review] {
        (loaded[comparison]?.prints[change.path] ?? [0]).map { Review(comparison: comparison, change: change.id, hunk: $0) }
    }

    /// Once all of its hunks are.
    func isReviewed(_ change: GitFileChange) -> Bool {
        marks.isSuperset(of: reviews(of: change))
    }

    var reviewedCount: Int { files.count(where: isReviewed) }

    /// How far a file with more than one hunk is; nil for any other.
    func progress(of change: GitFileChange) -> (reviewed: Int, of: Int)? {
        let all = reviews(of: change)
        return all.count > 1 ? (all.count(where: marks.contains), all.count) : nil
    }

    func toggleReviewed(_ change: GitFileChange) {
        let all = reviews(of: change)
        if marks.isSuperset(of: all) { marks.subtract(all) } else { marks.formUnion(all) }
    }

    /// The hunks of the file shown that are reviewed, by their place among them.
    var reviewedHunks: Set<Int> {
        guard let selected else { return [] }

        let marks = marks
        return Set(reviews(of: selected).enumerated().filter { marks.contains($0.element) }.map(\.offset))
    }

    func toggleReviewed(hunk: Int) {
        guard let selected else { return }

        let all = reviews(of: selected)
        guard all.indices.contains(hunk) else { return }

        if marks.remove(all[hunk]) == nil { marks.insert(all[hunk]) }
    }

    // MARK: Notes

    /// What was written about the changes of this project, wherever it is. It is kept when its lines change.
    private(set) var notes: [DiffNote] {
        get { directoryURL.flatMap { written[$0] } ?? [] }
        set { if let directoryURL { written[directoryURL] = newValue } }
    }

    /// Those that have something to say.
    var notesToSend: [DiffNote] { notes.filter { !$0.isBlank } }

    /// The ones on the file shown.
    var notesShown: [DiffNote] {
        notes.filter { $0.comparison == comparison && $0.path == document?.path }
    }

    /// Begins a note on some lines of the file shown, or goes back to the one that is there. Gives its id.
    func note(on lines: Range<Int>) -> DiffNote.ID? {
        guard let document, let note = DiffNote(on: lines, of: document, in: comparison) else { return nil }
        if let known = notesShown.first(where: { $0.line(in: document) == lines.upperBound - 1 }) { return known.id }

        notes.append(note)
        return note.id
    }

    func write(_ text: String, in id: DiffNote.ID) {
        guard let index = notes.firstIndex(where: { $0.id == id }), notes[index].text != text else { return }

        notes[index].text = text
    }

    func removeNote(_ id: DiffNote.ID) {
        notes.removeAll { $0.id == id }
    }

    /// Gives the notes over, in the order of the files, and keeps none.
    func takeNotes() -> [DiffNote] {
        let places = Dictionary(files.enumerated().map { ($0.element.path, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let taken  = notesToSend.sorted {
            (places[$0.path] ?? .max, $0.path, $0.number ?? 0) < (places[$1.path] ?? .max, $1.path, $1.number ?? 0)
        }
        notes = []
        return taken
    }

    // MARK: Loading

    func load(directoryURL: URL?) {
        let normalizedURL = directoryURL?.standardizedFileURL
        if self.directoryURL != normalizedURL {
            cancel()
            self.directoryURL = normalizedURL
            workspace       = nil
            worktrees       = []
            mainBranch      = nil
            isNotRepository = false
            errorMessage    = nil
            comparison      = .uncommitted
            loaded          = [:]
            settleSelection()
        }
        startLoad()
    }

    func selectComparison(_ newComparison: GitComparison) {
        guard newComparison != comparison else { return }

        comparison = newComparison
        settleSelection()
        // Read already with the others, unless it is still on its way: then it goes first.
        if loaded[newComparison] == nil { startLoad() }
    }

    func refresh() {
        startLoad()
    }

    func cancel() {
        loadGeneration &+= 1
        loadTask?.cancel()
        loadTask = nil
        isLoading = false
    }

    private func startLoad() {
        cancel()
        guard let directoryURL else { return }

        let generation = loadGeneration
        isLoading = true
        loadTask  = Task { [weak self, service] in
            /// Nil once something newer is being read.
            @MainActor func current() -> GitChangesViewModel? {
                guard let self, generation == self.loadGeneration, !Task.isCancelled else { return nil }

                return self
            }
            do throws(GitError) {
                let workspace = try await service.inspect(at: directoryURL)
                guard let model = current() else { return }

                model.workspace       = workspace
                model.isNotRepository = false
                let worktrees = try await service.worktrees(in: workspace)
                let main      = await service.mainBranch(in: workspace)
                guard current() != nil else { return }

                model.worktrees  = worktrees
                // A branch says nothing next to itself.
                model.mainBranch = main == workspace.branchName ? nil : main
                if !model.comparisons.contains(model.comparison) { model.comparison = .uncommitted }

                // The one that is shown first, and the others for their counts.
                let first = model.comparison
                for comparison in [first] + model.comparisons.filter({ $0 != first }) {
                    let changes: GitChangeSet
                    do throws(GitError) {
                        changes = try await service.changes(in: workspace, comparison: comparison)
                    } catch {
                        guard comparison != first, error != .cancelled else { throw error }

                        // It says so when it is asked for.
                        current()?.loaded[comparison] = nil
                        continue
                    }
                    let read = await Self.read(changes, in: workspace.rootURL)
                    guard current() != nil else { return }

                    model.loaded[comparison] = read
                    if comparison == model.comparison {
                        model.errorMessage = nil
                        model.settleSelection()
                    }
                }
                model.isLoading = false
            } catch {
                guard let model = current() else { return }

                model.isLoading = false
                guard error != .cancelled else { return }

                model.loaded          = [:]
                model.isNotRepository = error == .notRepository
                model.errorMessage    = error == .notRepository ? nil : error.errorDescription
                if error == .notRepository {
                    model.workspace = nil
                    model.worktrees = []
                }
                model.settleSelection()
            }
        }
    }

    /// The first file when the one shown is not among them any more.
    private func settleSelection() {
        if loaded[comparison] != nil || loaded.isEmpty, selected == nil {
            selectedPath = files.first?.path
        }
        prepareDocument()
    }

    // MARK: Off the main thread

    @concurrent
    private nonisolated static func document(of patch: GitFilePatch, path: String) async -> DiffDocument {
        DiffDocument(path: path, patch: patch)
    }

    @concurrent
    private nonisolated static func read(_ set: GitChangeSet, in root: URL) async -> Loaded {
        var patches = GitFilePatch.files(in: set.patch)
        var notes  : [String: String] = [:]
        var bytes  = newFilesByteLimit
        var lines  = newFilesLineLimit
        // ponytail: the first new files only, as far as the limits go; one at a time as it is shown if that is ever missed.
        for (index, change) in set.changes.filter({ $0.status == .untracked }).enumerated() {
            // Nobody waits for it any more.
            guard !Task.isCancelled else { break }
            guard index < 200, bytes >= newFileLimit, lines >= DiffDocument.maximumLines else {
                notes[change.path] = "There are too many new files to show this one here."
                continue
            }

            switch newFile(at: root.appending(path: change.path)) {
            case .lines(let patch, let size):
                patches[change.path] = patch
                bytes -= size
                lines -= patch.lines.count
            case .none(let reason):
                notes[change.path] = reason
            }
        }
        let groups = GitChangeGroup.groups(of: set.changes)
        return Loaded(
            set    : set,
            groups : groups,
            files  : groups.flatMap(\.files),
            patches: patches,
            prints : patches.mapValues(\.fingerprints),
            longest: patches.values.map(\.lines.count).max() ?? 0,
            notes  : notes
        )
    }

    /// No more of the file is read than its limit, whatever it became since its size was asked for, and no more of its
    /// lines made than are shown.
    private nonisolated static func newFile(at url: URL) -> NewFile {
        let notText = NewFile.none(because: "Not a text file, so there are no lines to show.")
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return notText }
        guard let file = try? FileHandle(forReadingFrom: url) else { return .none(because: "This new file could not be read.") }

        defer { try? file.close() }
        do {
            guard var data = try file.read(upToCount: binaryPeek), !data.isEmpty else { return .none(because: "A new file with nothing in it.") }
            guard !data.contains(0) else { return notText }

            data.append(try file.read(upToCount: newFileLimit + 1 - data.count) ?? Data())
            guard data.count <= newFileLimit else {
                let limit = ByteCountFormatter.string(fromByteCount: Int64(newFileLimit), countStyle: .memory)
                return .none(because: "A new file of more than \(limit), too large to show here.")
            }
            guard !data.contains(0), let text = String(data: data, encoding: .utf8) else { return notText }

            return .lines(GitFilePatch(newFile: text, limit: DiffDocument.maximumLines), bytes: data.count)
        } catch {
            return .none(because: "This new file could not be read.")
        }
    }
}
