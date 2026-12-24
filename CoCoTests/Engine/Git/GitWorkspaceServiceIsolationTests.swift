import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Git work stays off the main actor")
struct GitWorkspaceServiceIsolationTests {

    private static let folder    = FileManager.default.temporaryDirectory
    private static let workspace = GitWorkspace(
        rootURL: folder, commonDirURL: folder, branchName: "main", headCommit: nil, isDetached: false, isUnborn: true
    )

    enum Entry: CaseIterable {
        case inspect, changes, worktrees, mainBranch, summary, history

        func run(_ service: GitWorkspaceService) async throws {
            switch self {
            case .inspect:    _ = try await service.inspect(at: folder)
            case .changes:    _ = try await service.changes(in: workspace, comparison: .uncommitted)
            case .worktrees:  _ = try await service.worktrees(in: workspace)
            case .mainBranch: _ = await service.mainBranch(in: workspace)
            case .summary:    _ = try await service.summary(at: folder)
            case .history:    _ = try await service.history(at: folder)
            }
        }
    }

    /// A read that is cancelled before it begins never waits for Git. So one that ran on its caller's actor would be
    /// over as soon as an immediate task is made there, and one that leaves it cannot be: nothing lets it back in.
    @Test("Each way in leaves the caller's actor before it does anything", arguments: Entry.allCases)
    func leavesTheCaller(_ entry: Entry) async {
        var isOver = false
        let task = Task.immediate { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            try? await entry.run(GitWorkspaceService())
            isOver = true
        }
        #expect(!isOver)
        await task.value
        #expect(isOver)
    }
}
