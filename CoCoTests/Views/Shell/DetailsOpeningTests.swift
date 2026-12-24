#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Details opening")
struct DetailsOpeningTests {

    /// A checkout of `fix`, with nothing in it.
    private struct Checkout: GitWorkspaceServing {

        var main: String? = "main"

        func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace {
            GitWorkspace(rootURL: directoryURL, commonDirURL: directoryURL, branchName: "fix", headCommit: "a", isDetached: false, isUnborn: false)
        }

        func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet {
            GitChangeSet(comparison: comparison, changes: [], patch: "", isTruncated: false, hasConflicts: false)
        }

        func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree] { [] }
        func mainBranch(in workspace: GitWorkspace) async -> String? { main }
        func history(at directoryURL: URL) async throws(GitError) -> GitHistory { GitHistory([]) }

        func summary(at directoryURL: URL) async throws(GitError) -> GitSummary {
            GitSummary(branch: "fix", files: 0, additions: 0, deletions: 0)
        }

        func add(_ worktree: GitNewWorktree, to workspace: GitWorkspace) async throws(GitError) {}
        func remove(_ worktree: GitWorktree, from workspace: GitWorkspace) async throws(GitError) {}
    }

    private let one = URL(filePath: "/nowhere/one")
    private let two = URL(filePath: "/nowhere/two")

    private func settle(_ model: GitChangesViewModel) async throws {
        for _ in 0 ..< 200 where model.isLoading { try await Task.sleep(for: .milliseconds(5)) }
        try #require(!model.isLoading)
    }

    @Test("Each project opens on the chosen comparison, and then stays on what the person picks", arguments: [
        (AppPreferences.DetailsComparison.uncommitted, GitComparison.uncommitted),
        (.staged, .staged),
        (.mainBranch, .branch(base: "main")),
    ])
    func opens(wanted: AppPreferences.DetailsComparison, expected: GitComparison) async throws {
        let model   = GitChangesViewModel(service: Checkout())
        var opening = DetailsOpening()
        for folder in [one, two] {
            opening.load(folder, in: model)
            opening.settle(on: wanted, in: model)
            try await settle(model)
            opening.settle(on: wanted, in: model)
            #expect(model.comparison == expected)

            model.selectComparison(.uncommitted)
            opening.load(folder, in: model)
            opening.settle(on: wanted, in: model)
            try await settle(model)
            opening.settle(on: wanted, in: model)
            #expect(model.comparison == .uncommitted)
        }
    }

    @Test("With no branch to compare with it stays on what is not committed")
    func noMain() async throws {
        let model   = GitChangesViewModel(service: Checkout(main: "fix"))
        var opening = DetailsOpening()
        opening.load(one, in: model)
        opening.settle(on: .mainBranch, in: model)
        try await settle(model)
        opening.settle(on: .mainBranch, in: model)
        #expect(model.comparison == .uncommitted)
    }

    @Test("What was asked for by name, or picked in the meantime, is left alone")
    func leaves() async throws {
        let model   = GitChangesViewModel(service: Checkout())
        var opening = DetailsOpening()
        opening.load(one, in: model)
        opening.leaveAsIs()
        opening.settle(on: .staged, in: model)
        #expect(model.comparison == .uncommitted)

        opening.load(two, in: model)
        model.selectComparison(.staged)
        try await settle(model)
        opening.settle(on: .mainBranch, in: model)
        #expect(model.comparison == .staged)
    }
}
#endif
