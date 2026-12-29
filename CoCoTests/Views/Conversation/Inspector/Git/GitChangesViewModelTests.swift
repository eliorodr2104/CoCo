#if os(macOS)
import Foundation
import Observation
import Synchronization
import Testing
@testable import CoCo

@MainActor
struct GitChangesViewModelTests {

    private actor Repository: GitWorkspaceServing {

        private var sets: [GitComparison: [(path: String, line: String)]] = [
            .uncommitted: [("Sources/B.swift", "b"), ("README.md", "r"), ("Sources/A.swift", "a")],
            .staged     : [("Sources/A.swift", "a")],
        ]

        private var folders = ["/nowhere", "/nowhere-side", "/nowhere-gone"]

        func change(_ path: String, to line: String) {
            sets[.uncommitted] = sets[.uncommitted]?.map { $0.path == path ? (path, line) : $0 }
        }

        func remove(_ path: String) {
            sets[.uncommitted]?.removeAll { $0.path == path }
        }

        func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace {
            GitWorkspace(
                rootURL     : directoryURL,
                commonDirURL: directoryURL,
                branchName  : "fix",
                headCommit  : "abc1234",
                isDetached  : false,
                isUnborn    : false
            )
        }

        func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree] {
            folders.enumerated().map { index, path in
                GitWorktree(path: URL(filePath: path), branchName: path, headCommit: nil, isLocked: false, isBare: false, isPrimary: index == 0)
            }
        }

        func mainBranch(in workspace: GitWorkspace) async -> String? { "main" }

        func history(at directoryURL: URL) async throws(GitError) -> GitHistory {
            GitHistory([.init(hash: "abc1234", parents: [], subject: "one", isHead: true)])
        }

        func summary(at directoryURL: URL) async throws(GitError) -> GitSummary {
            guard !directoryURL.path.hasSuffix("gone") else { throw .invalidInput("There is no such folder.") }

            return GitSummary(branch: "fix", files: 0, additions: 0, deletions: 0)
        }

        func add(_ worktree: GitNewWorktree, to workspace: GitWorkspace) async throws(GitError) {
            guard !folders.contains(worktree.folder.path) else { throw .invalidInput("Something is there.") }

            folders.append(worktree.folder.path)
        }

        func remove(_ worktree: GitWorktree, from workspace: GitWorkspace) async throws(GitError) {
            folders.removeAll { $0 == worktree.path.path }
        }

        func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet {
            guard let files = sets[comparison] else { throw .timedOut }

            return GitChangeSet(
                comparison  : comparison,
                changes     : files.map { GitFileChange(path: $0.path, oldPath: nil, status: .modified, additions: 1, deletions: 0, isBinary: false) },
                // A hunk for each of the words.
                patch       : files.map { file in
                    "diff --git a/\(file.path) b/\(file.path)\n+++ b/\(file.path)\n" + file.line.split(separator: " ").enumerated()
                        .map { "@@ -\($0.offset * 10 + 1) +\($0.offset * 10 + 1) @@\n+\($0.element)\n" }.joined()
                }.joined(),
                isTruncated : false,
                hasConflicts: false
            )
        }
    }

    /// The same changes for every comparison, but those of the branch.
    private struct Fixed: GitWorkspaceServing {

        let set   : GitChangeSet
        let branch: GitChangeSet

        func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace {
            GitWorkspace(rootURL: directoryURL, commonDirURL: directoryURL, branchName: "fix", headCommit: "a", isDetached: false, isUnborn: false)
        }

        func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree] { [] }

        func mainBranch(in workspace: GitWorkspace) async -> String? { "main" }

        func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet {
            if case .branch = comparison { branch } else { set }
        }

        func history(at directoryURL: URL) async throws(GitError) -> GitHistory {
            GitHistory([])
        }

        func summary(at directoryURL: URL) async throws(GitError) -> GitSummary {
            GitSummary(branch: "fix", files: 0, additions: 0, deletions: 0)
        }

        func add(_ worktree: GitNewWorktree, to workspace: GitWorkspace) async throws(GitError) {}

        func remove(_ worktree: GitWorktree, from workspace: GitWorkspace) async throws(GitError) {}
    }

    private static func set(
        _ files    : [(path: String, isBinary: Bool)],
        patch      : String,
        isTruncated: Bool = false,
        untracked  : GitChangeSet.Untracked = .listed
    ) -> GitChangeSet {
        GitChangeSet(
            comparison  : .uncommitted,
            changes     : files.map { GitFileChange(path: $0.path, oldPath: nil, status: .modified, additions: 1, deletions: 0, isBinary: $0.isBinary) },
            patch       : patch,
            isTruncated : isTruncated,
            hasConflicts: false,
            untracked   : untracked
        )
    }

    private static func patch(_ path: String, _ lines: String...) -> String {
        "diff --git a/\(path) b/\(path)\n--- a/\(path)\n+++ b/\(path)\n@@ -1 +1 @@\n" + lines.map { "+\($0)\n" }.joined()
    }

    private let repository = Repository()

    private func loaded() async throws -> GitChangesViewModel {
        let model = GitChangesViewModel(service: repository)
        model.load(directoryURL: URL(filePath: "/nowhere"))
        try await settle(model)
        return model
    }

    private func settle(_ model: GitChangesViewModel) async throws {
        for _ in 0 ..< 200 where model.isLoading { try await Task.sleep(for: .milliseconds(5)) }
        try #require(!model.isLoading)
    }

    private func wait(until isDone: () -> Bool) async throws {
        for _ in 0 ..< 200 where !isDone() { try await Task.sleep(for: .milliseconds(5)) }
        try #require(isDone())
    }

    @Test("Every comparison is counted, and one that fails costs the others nothing")
    func counts() async throws {
        let model = try await loaded()
        #expect(model.comparisons == [.uncommitted, .staged, .branch(base: "main")])
        #expect(model.comparisons.map(model.count) == [3, 1, nil])
        #expect(model.errorMessage == nil)
    }

    @Test("Files follow each other as they are listed, round from the last to the first")
    func steps() async throws {
        let model = try await loaded()
        #expect(model.files.map(\.path) == ["README.md", "Sources/B.swift", "Sources/A.swift"])
        #expect(model.selected?.path == "README.md")
        model.step(by: -1)
        #expect(model.selected?.path == "Sources/A.swift" && model.position == 2)

        // It stays where the other comparison has it, and goes to the first where it has not.
        model.selectComparison(.staged)
        #expect(model.position == 0)
        model.selectComparison(.uncommitted)
        #expect(model.selected?.path == "Sources/A.swift")
        model.step(by: 1)
        model.selectComparison(.staged)
        #expect(model.selected?.path == "Sources/A.swift")
    }

    @Test("Details go on to the commits and the worktrees, which are read only then, and back to the same comparison")
    func sections() async throws {
        let model = try await loaded()
        model.selectComparison(.staged)
        #expect(model.section == nil && model.graph == nil && model.worktreeStates.isEmpty)

        model.select(.commits)
        try await wait { model.graph != nil }
        #expect(model.section == .commits && model.comparison == .staged)
        #expect(model.graph?.rows.map(\.commit.subject) == ["one"])

        model.select(.worktrees)
        try await wait { model.worktreeStates.count == 3 }
        #expect(model.checkouts.count == 3)
        #expect(model.checkouts.map(model.isHere) == [true, false, false])
        #expect(model.worktreeStates[model.checkouts[2].id] == .missing)
        if case .found? = model.worktreeStates[model.checkouts[1].id] {} else { Issue.record("Not looked at") }

        model.select(.changes)
        #expect(model.section == .changes && model.comparison == .staged)
    }

    @Test("Details start with nothing open, keep the order things were opened in, and can be emptied again")
    func opensAndCloses() async throws {
        let model = try await loaded()
        #expect(model.openSections.isEmpty && model.section == nil)

        [GitSection.worktrees, .changes, .commits, .changes].forEach(model.select)
        #expect(model.openSections == [.worktrees, .changes, .commits] && model.section == .changes)

        // One that is not looked at goes without a change of what is.
        model.close(.worktrees)
        #expect(model.openSections == [.changes, .commits] && model.section == .changes)
        // Then the one that takes its place, which is read as if it was chosen.
        model.close(.changes)
        #expect(model.section == .commits)
        try await wait { model.graph != nil }

        model.select(.changes)
        model.close(.changes)
        #expect(model.section == .commits, "The last one gives way to the one before it")
        model.close(.commits)
        model.close(.commits)
        #expect(model.openSections.isEmpty && model.section == nil)
        #expect(InspectorTab.chosen(section: model.section, terminal: nil, among: []) == nil)
    }

    @Test("A worktree that is made or removed is in the list, and one that is refused says why")
    func changesWorktrees() async throws {
        let model = try await loaded()
        model.select(.worktrees)
        #expect(model.bases == ["fix", "main"])

        let new = GitNewWorktree(branch: "new", base: "fix", folder: URL(filePath: "/nowhere-new"))
        #expect(await model.add(new))
        try await settle(model)
        #expect(model.checkouts.map(\.path.path).last == "/nowhere-new")

        #expect(await !model.add(new))
        #expect(model.worktreeError == "Something is there." && !model.isChangingWorktrees)
        model.dismissWorktreeError()
        #expect(model.worktreeError == nil)

        await model.remove(try #require(model.checkouts.last))
        try await settle(model)
        #expect(model.checkouts.count == 3)
    }

    @Test("The rows of the diff open it, go on to another file in it, and close it")
    func pressesFiles() async throws {
        let model = try await loaded()
        let card  = DiffCardModel()
        let files = model.files
        card.press(files[1], of: model) { nil }
        #expect(card.isOpen && model.selectedPath == files[1].path)

        let opened = card.card?.id
        card.press(files[2], of: model) { nil }
        #expect(card.isOpen && card.card?.id == opened && model.selectedPath == files[2].path)

        card.press(files[2], of: model) { nil }
        #expect(!card.isOpen && card.phase == .returning)
        // Again before it is back in its words.
        card.press(files[2], of: model) { nil }
        #expect(card.isOpen)
    }

    @Test("A light knows where a file of the tree is, and the ring it grows from")
    func placesFiles() {
        let changes = ["README.md", "Sources/A.swift", "Sources/B.swift", "Tests/C.swift"].map {
            GitFileChange(path: $0, oldPath: nil, status: .modified, additions: 1, deletions: 0, isBinary: false)
        }
        let groups = GitChangeGroup.groups(of: changes)
        let head   = ChangeTree.headHeight, folder = ChangeTree.folderHeight, row = ChangeFileRow.height

        #expect(ChangeTree.place(of: "README.md", in: groups, folded: []) == TreePlace(fork: head / 2, radius: TreePath.head, row: head + row / 2))
        let fork = head + row + folder / 2
        #expect(ChangeTree.place(of: "Sources/B.swift", in: groups, folded: []) == TreePlace(fork: fork, radius: TreePath.knot, row: fork + folder / 2 + row * 1.5))

        // Put away, it is in its folder's ring, and the ones under it are higher up.
        let folded: Set = [groups[1].id]
        #expect(ChangeTree.place(of: "Sources/B.swift", in: groups, folded: folded) == TreePlace(fork: fork, radius: TreePath.knot, row: nil))
        #expect(ChangeTree.place(of: "Tests/C.swift", in: groups, folded: folded)?.fork == fork + folder)
        #expect(ChangeTree.place(of: "Nowhere.swift", in: groups, folded: []) == nil)
    }

    @Test("A review holds until the file changes")
    func reviews() async throws {
        let model = try await loaded()
        for file in model.files.prefix(2) { model.toggleReviewed(file) }
        #expect(model.reviewedCount == 2)

        await repository.change("README.md", to: "other")
        model.refresh()
        try await settle(model)
        #expect(model.files.map(model.isReviewed) == [false, true, false])
        model.toggleReviewed(model.files[1])
        #expect(model.reviewedCount == 0)
    }

    @Test("The counts are each comparison's own, follow the marks and what is read again, and go with the project")
    func keepsCounts() async throws {
        let model = try await loaded()
        model.toggleReviewed(try #require(model.files.last))
        #expect(model.reviewedCount == 1)
        model.selectComparison(.staged)
        #expect(model.reviewedCount == 0)
        model.toggleReviewed(hunk: 0)
        #expect(model.reviewedCount == 1)
        model.toggleReviewed(hunk: 0)
        #expect(model.reviewedCount == 0)
        model.selectComparison(.uncommitted)
        #expect(model.reviewedCount == 1)

        // Changed, it is not reviewed any more, and back as it was, it is.
        for (line, count) in [("other", 0), ("a", 1)] {
            await repository.change("Sources/A.swift", to: line)
            model.refresh()
            try await settle(model)
            #expect(model.reviewedCount == count && model.count(of: .uncommitted) == 3)
        }

        await repository.remove("README.md")
        model.refresh()
        try await settle(model)
        #expect(model.reviewedCount == 1 && model.count(of: .uncommitted) == 2)

        model.load(directoryURL: URL(filePath: "/elsewhere"))
        #expect(model.reviewedCount == 0 && model.count(of: .uncommitted) == nil)
        try await settle(model)
        #expect(model.reviewedCount == 0 && model.count(of: .uncommitted) == 2)
        model.load(directoryURL: URL(filePath: "/nowhere"))
        try await settle(model)
        #expect(model.reviewedCount == 1)
    }

    @Test("What shows the counts is told only when one of them is another")
    func tellsCounts() async throws {
        let model = try await loaded()
        let told  = Mutex(0)
        withObservationTracking {
            _ = model.reviewedCount
            _ = model.comparisons.map(model.count)
        } onChange: {
            told.withLock { $0 += 1 }
        }
        await repository.change("README.md", to: "other")
        model.refresh()
        try await settle(model)
        #expect(told.withLock { $0 } == 0)

        model.toggleReviewed(model.files[0])
        #expect(told.withLock { $0 } == 1)
    }

    @Test("What shows the files is told only of a reading that found something else")
    func tellsFiles() async throws {
        let model = try await loaded()
        let told  = Mutex(0)
        withObservationTracking {
            _ = model.files
        } onChange: {
            told.withLock { $0 += 1 }
        }
        model.refresh()
        try await settle(model)
        #expect(told.withLock { $0 } == 0)

        // The same files, with another line in one of them.
        await repository.change("README.md", to: "other")
        model.refresh()
        try await settle(model)
        #expect(told.withLock { $0 } == 1)
    }

    @Test("Hunks are reviewed one by one, a file once they all are, and only one that changed is to be looked at again")
    func reviewsHunks() async throws {
        await repository.change("README.md", to: "one two one")
        let model = try await loaded()
        let file  = model.files[0]
        #expect(model.progress(of: file)?.of == 3)

        // Two that say the same are two.
        model.toggleReviewed(hunk: 0)
        #expect(model.reviewedHunks == [0])
        model.toggleReviewed(hunk: 1)
        #expect(!model.isReviewed(file))
        model.toggleReviewed(hunk: 2)
        #expect(model.isReviewed(file) && model.reviewedCount == 1)

        await repository.change("README.md", to: "one three one")
        model.refresh()
        try await settle(model)
        #expect(!model.isReviewed(file))
        #expect(model.reviewedHunks == [0, 2])

        // The file's own button completes it, and then takes all of it back.
        model.toggleReviewed(file)
        #expect(model.reviewedHunks == [0, 1, 2])
        model.toggleReviewed(file)
        #expect(model.reviewedHunks.isEmpty)
    }

    @Test("The lines of a file never stand under another's name, nor under another comparison")
    func neverShowsOtherLines() async throws {
        let model = try await loaded()
        func shown() async throws -> DiffDocument {
            for _ in 0 ..< 200 where model.document == nil { try await Task.sleep(for: .milliseconds(5)) }
            return try #require(model.document)
        }
        #expect(try await shown().path == "README.md")
        model.step(by: 1)
        #expect(model.document == nil)
        #expect(try await shown().path == "Sources/B.swift")

        model.step(by: 1)
        #expect(try await shown().path == "Sources/A.swift")
        model.selectComparison(.staged)
        #expect(model.selected?.path == "Sources/A.swift" && model.document == nil)
        #expect(try await shown().path == "Sources/A.swift")

        // Read again, the same lines stay where they are.
        model.refresh()
        #expect(model.document != nil)
        try await settle(model)
        #expect(model.document != nil)
    }

    @Test("What is not all shown cannot be reviewed: a picture, a file with no lines, one that was cut or is too long")
    func refusesReviews() async throws {
        let long = (0 ... DiffDocument.maximumLines).map { "+\($0)\n" }.joined()
        let set  = Self.set(
            [("long", false), ("none", false), ("picture", true), ("whole", false), ("cut", false)],
            patch: "diff --git a/long b/long\n+++ b/long\n@@ -1 +1 @@\n" + long
                + Self.patch("whole", "a") + Self.patch("cut", "a", "b"),
            isTruncated: true
        )
        let model = GitChangesViewModel(service: Fixed(set: set, branch: set))
        model.load(directoryURL: URL(filePath: "/nowhere"))
        try await settle(model)

        for file in model.files {
            #expect(model.canReview(file) == (file.path == "whole"))
            model.toggleReviewed(file)
        }
        #expect(model.files.filter(model.isReviewed).map(\.path) == ["whole"])
        #expect(model.reviewedCount == 1)

        let cut = try #require(model.files.first { $0.path == "cut" })
        model.select(cut)
        #expect(model.isCut)
        model.toggleReviewed(hunk: 0)
        #expect(model.reviewedHunks.isEmpty)
    }

    @Test("New files that are left out are told")
    func tellsOmissions() async throws {
        let model = GitChangesViewModel(service: Fixed(
            set   : Self.set([("a", false), ("new/", false)], patch: Self.patch("a", "x"), untracked: .byFolder),
            branch: Self.set([], patch: "", untracked: .omitted)
        ))
        model.load(directoryURL: URL(filePath: "/nowhere"))
        try await settle(model)
        #expect(model.omissionNote?.contains("by folder") == true)
        model.selectComparison(.branch(base: "main"))
        #expect(model.omissionNote == "New files not in Git yet are left out.")
        #expect(try await loaded().omissionNote == nil)
    }

    @Test("A note stays with its project, outlives its line, and goes into the message with it")
    func notes() async throws {
        await repository.change("README.md", to: "one two")
        let model = try await loaded()
        for _ in 0 ..< 200 where model.document == nil { try await Task.sleep(for: .milliseconds(5)) }
        let document = try #require(model.document)
        let line     = try #require(document.lines.firstIndex { $0.number == 11 })
        let id       = try #require(model.note(on: line ..< line + 1))
        #expect(model.note(on: line ..< line + 1) == id)
        #expect(model.notesToSend.isEmpty)
        model.write("Why two?", in: id)
        #expect(model.notesShown.first?.line(in: document) == line)

        await repository.change("README.md", to: "one other")
        model.load(directoryURL: URL(filePath: "/elsewhere"))
        #expect(model.notes.isEmpty)
        model.load(directoryURL: URL(filePath: "/nowhere"))
        try await settle(model)
        for _ in 0 ..< 200 where model.document?.text.contains("other") != true { try await Task.sleep(for: .milliseconds(5)) }
        let changed = try #require(model.document)
        #expect(model.notesShown.first?.line(in: changed) == line)

        let composer = ComposerViewModel(recipient: "CoCo")
        composer.draft = "Before."
        composer.take(model.takeNotes())
        #expect(model.notes.isEmpty)
        #expect(composer.pieces.count == 1)
        #expect(PromptPieces.written(composer.draft, with: composer.pieces) == "Before.\n\n`two` in README.md:11\nWhy two?\n")
        #expect(composer.draftQuotes == composer.pieces)
    }
}
#endif
