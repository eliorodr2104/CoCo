import Foundation
import Observation

/// What changed in the project's checkout, as `Details` and the diff over the composer both show it: they share
/// the comparison and the file. `Details` have its commits and its worktrees too (`COCO-014`). What is read last wins.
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

    nonisolated private struct Loaded: Sendable, Equatable {

        let set    : GitChangeSet
        let groups : [GitChangeGroup]
        /// Every file, in the order they are listed.
        let files  : [GitFileChange]
        /// The changed lines of each file, by its path.
        let patches: [String: GitFilePatch]
        /// What tells one state of each hunk of those lines from another. Only of files whose lines are all shown: the
        /// others cannot be reviewed here.
        let prints : [String: [Int]]
        /// The file the patch was cut in the middle of.
        let cutPath: String?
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
    private var sectionTask: Task<Void, Never>?

    private(set) var directoryURL: URL?
    private(set) var workspace: GitWorkspace?
    private(set) var worktrees: [GitWorktree] = []
    private(set) var isNotRepository = false
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private(set) var comparison: GitComparison = .uncommitted
    /// The parts of `Details` that are open, as they were opened. None at first.
    private(set) var openSections: [GitSection] = []
    /// The one that is looked at; nil while none is open.
    private(set) var section: GitSection?
    /// The latest commits; nil until they are read.
    private(set) var graph: GitGraph?
    private(set) var graphError: String?
    /// How each worktree was found, by its id. One not looked at yet is not there.
    private(set) var worktreeStates: [GitWorktree.ID: GitWorktreeState] = [:]
    /// A worktree is being made or removed.
    private(set) var isChangingWorktrees = false
    private(set) var worktreeError: String?
    /// The branch others are compared with; nil offers no such comparison.
    private var mainBranch: String?
    // Written only by `keep` and `forgetLoaded`, which bring the two counts along.
    private var loaded: [GitComparison: Loaded] = [:]
    /// How many files each comparison has. Apart from the rest, so what shows a count is not drawn again for the lines.
    private var counts: [GitComparison: Int] = [:]
    /// How many of them are reviewed.
    private var reviewedCounts: [GitComparison: Int] = [:]

    /// The file that is shown. It stays when another comparison has it too.
    private(set) var selectedPath: String?
    /// Its lines, once they are ready; nil for one with none to show.
    private(set) var document: DiffDocument?
    /// What the lines in `document` are compared with.
    private var documentComparison: GitComparison?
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

    /// Every file, in the order they are listed.
    var files: [GitFileChange] { files(of: comparison) }

    // Of any of them, as one still goes out of sight after another is chosen.

    func groups(of comparison: GitComparison) -> [GitChangeGroup] { loaded[comparison]?.groups ?? [] }

    func files(of comparison: GitComparison) -> [GitFileChange] { loaded[comparison]?.files ?? [] }

    /// How many files `comparison` has, once it is known.
    func count(of comparison: GitComparison) -> Int? {
        counts[comparison]
    }

    /// The folders with files in them, the repository's own first.
    var checkouts: [GitWorktree] { worktrees.filter { !$0.isBare } }

    func isHere(_ worktree: GitWorktree) -> Bool {
        worktree.path.standardizedFileURL.path == workspace?.rootURL.standardizedFileURL.path
    }

    /// Where a new worktree can start from.
    var bases: [String] {
        guard let workspace, !workspace.isUnborn else { return [] }

        return [workspace.branchName ?? "HEAD"] + (mainBranch.map { [$0] } ?? [])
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
    func emptyNote(of comparison: GitComparison) -> String? {
        if isNotRepository { return "This folder is not a Git repository." }
        if let errorMessage { return errorMessage }
        guard let set = loaded[comparison]?.set, set.changes.isEmpty else { return nil }

        return switch comparison {
        case .uncommitted:      "Nothing to commit on \(headerBranchTitle)."
        case .staged:           "Nothing is staged."
        case .branch(let base): "\(headerBranchTitle) is the same as \(base)."
        }
    }

    /// Which new files are not among the listed ones, when some may be missing.
    var omissionNote: String? {
        guard let changeSet else { return nil }

        return switch changeSet.untracked {
        case .listed:   nil
        case .byFolder: "Too many new files to name: some are listed by folder."
        case .omitted:
            if case .branch = comparison { "New files not in Git yet are left out." } else { "Too many new files to list them." }
        }
    }

    /// Whether the patch ended before the file shown did.
    var isCut: Bool {
        selectedPath.map { $0 == loaded[comparison]?.cutPath } ?? false
    }

    private func patch(of change: GitFileChange) -> GitFilePatch? {
        loaded[comparison]?.patches[change.path]
    }

    /// Keeps the lines as they are when nothing in them changed, and so the reader's place in them. Those of another
    /// file, or of another comparison, go at once: they never stand under a name that is not theirs.
    private func prepareDocument() {
        documentTask?.cancel()
        if document?.path != selected?.path || documentComparison != comparison { document = nil }
        documentComparison = comparison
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
        set {
            guard let directoryURL else { return }

            reviews[directoryURL] = newValue
            // A mark is of one comparison, and only the one that is shown is marked.
            countReviewed(in: comparison)
        }
    }

    /// One for each of the file's hunks; none for a file that cannot be reviewed.
    private func reviews(of change: GitFileChange, in comparison: GitComparison) -> [Review] {
        (loaded[comparison]?.prints[change.path] ?? []).map { Review(comparison: comparison, change: change.id, hunk: $0) }
    }

    /// Whether all that changed in it is shown here. With no lines, or only some, nobody could have looked at it, nor
    /// could it be told when it changes again.
    func canReview(_ change: GitFileChange) -> Bool {
        loaded[comparison]?.prints[change.path]?.isEmpty == false
    }

    /// Once all of its hunks are.
    func isReviewed(_ change: GitFileChange) -> Bool { isReviewed(change, in: comparison) }

    private func isReviewed(_ change: GitFileChange, in comparison: GitComparison) -> Bool {
        let all = reviews(of: change, in: comparison)
        return !all.isEmpty && marks.isSuperset(of: all)
    }

    var reviewedCount: Int { reviewedCounts[comparison] ?? 0 }

    private func countReviewed(in comparison: GitComparison) {
        let count = loaded[comparison].map { $0.files.count { isReviewed($0, in: comparison) } }
        // Written, even the same count draws again whatever shows it.
        if reviewedCounts[comparison] != count { reviewedCounts[comparison] = count }
    }

    /// How far a file with more than one hunk is; nil for any other.
    func progress(of change: GitFileChange) -> (reviewed: Int, of: Int)? {
        let all = reviews(of: change, in: comparison)
        return all.count > 1 ? (all.count(where: marks.contains), all.count) : nil
    }

    func toggleReviewed(_ change: GitFileChange) {
        let all = reviews(of: change, in: comparison)
        if marks.isSuperset(of: all) { marks.subtract(all) } else { marks.formUnion(all) }
    }

    /// The hunks of the file shown that are reviewed, by their place among them.
    var reviewedHunks: Set<Int> {
        guard let selected else { return [] }

        let marks = marks
        return Set(reviews(of: selected, in: comparison).enumerated().filter { marks.contains($0.element) }.map(\.offset))
    }

    func toggleReviewed(hunk: Int) {
        guard let selected else { return }

        let all = reviews(of: selected, in: comparison)
        guard all.indices.contains(hunk) else { return }

        marks.formSymmetricDifference([all[hunk]])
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
            forgetLoaded()
            graph           = nil
            graphError      = nil
            worktreeStates  = [:]
            worktreeError   = nil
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

    /// Shows a part of `Details`, and opens it first when it is not.
    func select(_ section: GitSection) {
        if !openSections.contains(section) { openSections.append(section) }
        guard section != self.section else { return }

        self.section = section
        loadSection()
    }

    /// Closes a part of `Details`. The one that takes its place is looked at instead, or the one before it.
    func close(_ section: GitSection) {
        guard let index = openSections.firstIndex(of: section) else { return }

        openSections.remove(at: index)
        guard section == self.section else { return }

        self.section = openSections.isEmpty ? nil : openSections[min(index, openSections.count - 1)]
        loadSection()
    }

    func refresh() {
        startLoad()
    }

    func cancel() {
        loadGeneration &+= 1
        loadTask?.cancel()
        loadTask = nil
        isLoading = false
        sectionTask?.cancel()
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
                        current()?.keep(nil, for: comparison)
                        continue
                    }
                    let read = await Self.read(changes, in: workspace.rootURL, known: model.loaded[comparison])
                    guard current() != nil else { return }

                    if let read { model.keep(read, for: comparison) }
                    if comparison == model.comparison {
                        model.errorMessage = nil
                        model.settleSelection()
                    }
                }
                model.isLoading = false
                model.loadSection()
            } catch {
                guard let model = current() else { return }

                model.isLoading = false
                guard error != .cancelled else { return }

                model.forgetLoaded()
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

    private func keep(_ read: Loaded?, for comparison: GitComparison) {
        // To take out what is not there would draw the rows of the others again, too.
        if read != nil || loaded[comparison] != nil { loaded[comparison] = read }
        let count = read?.set.changes.count
        if counts[comparison] != count { counts[comparison] = count }
        countReviewed(in: comparison)
    }

    private func forgetLoaded() {
        loaded         = [:]
        counts         = [:]
        reviewedCounts = [:]
    }

    /// The commits, or how each worktree is, only while they are looked at.
    private func loadSection() {
        sectionTask?.cancel()
        guard let section, section != .changes, let workspace else { return }

        let checkouts = checkouts
        sectionTask = Task { [weak self, service] in
            if section == .commits {
                let read: Result<GitGraph, GitError>
                do throws(GitError) {
                    read = .success(await Self.graph(of: try await service.history(at: workspace.rootURL)))
                } catch {
                    read = .failure(error)
                }
                guard let self, !Task.isCancelled else { return }

                switch read {
                case .success(let graph):
                    self.graph = graph
                    graphError = nil
                case .failure(let error):
                    graphError = workspace.isUnborn ? nil : error.errorDescription
                }
            } else {
                for worktree in checkouts {
                    let state: GitWorktreeState
                    do throws(GitError) {
                        state = .found(try await service.summary(at: worktree.path))
                    } catch {
                        if case .invalidInput = error { state = .missing } else { state = .unreadable }
                    }
                    guard let self, !Task.isCancelled else { return }

                    worktreeStates[worktree.id] = state
                }
            }
        }
    }

    // MARK: Worktrees

    /// Makes a worktree, and says whether it is there.
    func add(_ worktree: GitNewWorktree) async -> Bool {
        await changeWorktrees { service, workspace throws(GitError) in try await service.add(worktree, to: workspace) }
    }

    /// Takes a worktree away with its folder. Git does not, when something in it is not committed.
    func remove(_ worktree: GitWorktree) async {
        if await changeWorktrees({ service, workspace throws(GitError) in try await service.remove(worktree, from: workspace) }) {
            worktreeStates[worktree.id] = nil
        }
    }

    func dismissWorktreeError() {
        worktreeError = nil
    }

    private func changeWorktrees(
        _ change: (any GitWorkspaceServing, GitWorkspace) async throws(GitError) -> Void
    ) async -> Bool {
        guard let workspace, !isChangingWorktrees else { return false }

        let project = directoryURL
        isChangingWorktrees = true
        worktreeError       = nil
        defer { isChangingWorktrees = false }
        do throws(GitError) {
            try await change(service, workspace)
        } catch {
            if project == directoryURL { worktreeError = error.errorDescription }
            return false
        }
        // Another project is on screen by now.
        if project == directoryURL { startLoad() }
        return true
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
    private nonisolated static func graph(of history: GitHistory) async -> GitGraph {
        GitGraph(history.commits)
    }

    @concurrent
    private nonisolated static func document(of patch: GitFilePatch, path: String) async -> DiffDocument {
        DiffDocument(path: path, patch: patch)
    }

    /// Nil when there is nothing in it that `known` does not say: kept again, even the same draws all its rows again.
    @concurrent
    private nonisolated static func read(_ set: GitChangeSet, in root: URL, known: Loaded?) async -> Loaded? {
        var patches = GitFilePatch.files(in: set.patch)
        var notes  : [String: String] = [:]
        var bytes  = newFilesByteLimit
        var lines  = newFilesLineLimit
        // ponytail: the first new files only, as far as the limits go; one at a time as it is shown if that is ever missed.
        for (index, change) in set.changes.filter({ $0.status == .untracked }).enumerated() {
            // Nobody waits for it any more.
            guard !Task.isCancelled else { break }
            guard !change.path.hasSuffix("/") else {
                notes[change.path] = "A folder with new files, which are not listed one by one."
                continue
            }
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
        let groups  = GitChangeGroup.groups(of: set.changes)
        let cutPath = set.isTruncated ? GitFilePatch.lastPath(in: set.patch) : nil
        let read    = Loaded(
            set    : set,
            groups : groups,
            files  : groups.flatMap(\.files),
            patches: patches,
            prints : patches
                .filter { $0.key != cutPath && $0.value.lines.count + $0.value.leftOver <= DiffDocument.maximumLines }
                .mapValues(\.fingerprints),
            cutPath: cutPath,
            longest: patches.values.map(\.lines.count).max() ?? 0,
            notes  : notes
        )
        return read == known ? nil : read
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
