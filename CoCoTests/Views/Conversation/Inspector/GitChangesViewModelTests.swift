#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct GitChangesViewModelTests {

    private actor Repository: GitWorkspaceServing {

        private var sets: [GitComparison: [(path: String, line: String)]] = [
            .uncommitted: [("Sources/B.swift", "b"), ("README.md", "r"), ("Sources/A.swift", "a")],
            .staged     : [("Sources/A.swift", "a")],
        ]

        func change(_ path: String, to line: String) {
            sets[.uncommitted] = sets[.uncommitted]?.map { $0.path == path ? (path, line) : $0 }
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

        func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree] { [] }

        func mainBranch(in workspace: GitWorkspace) async -> String? { "main" }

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
