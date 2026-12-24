import Foundation
import Testing
@testable import CoCo

struct GitWorkspaceServiceTests {

    private struct TempRepo {
        let rootURL: URL
        let containerURL: URL

        static func create() throws -> TempRepo {
            let container = FileManager.default.temporaryDirectory
                .appendingPathComponent("coco-git-test-\(UUID().uuidString)", isDirectory: true)
            let root = container.appendingPathComponent("repo", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            return TempRepo(rootURL: root, containerURL: container)
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: containerURL)
        }

        @discardableResult
        func git(_ args: String...) throws -> String {
            try git(arguments: args)
        }

        @discardableResult
        func git(arguments: [String], cwd: URL? = nil) throws -> String {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = [
                "-c", "user.name=CoCo Test",
                "-c", "user.email=test@example.invalid",
                "-c", "core.hooksPath=/dev/null",
                "-c", "commit.gpgsign=false",
            ] + arguments
            process.currentDirectoryURL = cwd ?? rootURL
            var env = ProcessInfo.processInfo.environment
            env["GIT_CONFIG_NOSYSTEM"] = "1"
            env["GIT_TERMINAL_PROMPT"] = "0"
            env["LC_ALL"] = "C"
            process.environment = env

            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe
            try process.run()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()

            let stdout = String(decoding: outData, as: UTF8.self)
            let stderr = String(decoding: errData, as: UTF8.self)
            if process.terminationStatus != 0 {
                throw GitError.commandFailed(exitCode: process.terminationStatus, detail: stderr)
            }
            return stdout
        }

        func writeFile(_ relativePath: String, content: Data) throws {
            let fileURL = rootURL.appendingPathComponent(relativePath)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try content.write(to: fileURL)
        }

        func writeText(_ relativePath: String, _ text: String) throws {
            try writeFile(relativePath, content: Data(text.utf8))
        }
    }

    @Test("Plain non-git directory returns notRepository")
    func plainFolderReturnsNotRepository() async throws {
        let repo = try TempRepo.create()
        defer { repo.cleanup() }

        let service = GitWorkspaceService()
        do {
            _ = try await service.inspect(at: repo.rootURL)
            Issue.record("Expected GitError.notRepository for a plain folder")
        } catch {
            #expect(error == .notRepository)
        }
    }

    @Test("Detects unborn branch before initial commit")
    func unbornBranchInspection() async throws {
        let repo = try TempRepo.create()
        defer { repo.cleanup() }

        try repo.git("init", "-b", "main")

        let service = GitWorkspaceService()
        let workspace = try await service.inspect(at: repo.rootURL)

        #expect(workspace.isUnborn)
        #expect(!workspace.isDetached)
        #expect(workspace.branchName == "main")
        #expect(workspace.headCommit == nil)
    }

    @Test("Detects detached HEAD commit")
    func detachedHeadInspection() async throws {
        let repo = try TempRepo.create()
        defer { repo.cleanup() }

        try repo.git("init", "-b", "main")
        try repo.writeText("README.md", "hello\n")
        try repo.git("add", "README.md")
        try repo.git("commit", "-m", "initial")
        let commit = try repo.git("rev-parse", "HEAD").trimmingCharacters(in: .whitespacesAndNewlines)
        try repo.git("checkout", "--detach", commit)

        let service = GitWorkspaceService()
        let workspace = try await service.inspect(at: repo.rootURL)

        #expect(workspace.isDetached)
        #expect(!workspace.isUnborn)
        #expect(workspace.branchName == nil)
        #expect(workspace.headCommit == commit)
    }

    @Test("Reports staged, unstaged, renamed, untracked, binary, and Unicode changes accurately")
    func changesAcrossComparisons() async throws {
        let repo = try TempRepo.create()
        defer { repo.cleanup() }

        try repo.git("init", "-b", "main")
        try repo.writeText("tracked.txt", "line1\nline2\n")
        try repo.writeText("rename source.txt", "alpha\nbeta\ngamma\n")
        try repo.writeFile("image.bin", content: Data([0x00, 0x01, 0x02, 0xFF]))
        try repo.git("add", ".")
        try repo.git("commit", "-m", "initial")

        // Create branch comparison commit
        try repo.git("checkout", "-b", "feature/unicode")
        try repo.writeText("branch file.txt", "branch change\n")
        try repo.git("add", "branch file.txt")
        try repo.git("commit", "-m", "branch edit")

        // Staged rename + staged new Unicode file
        try repo.git("mv", "rename source.txt", "renamed café.txt")
        try repo.writeText("staged 日本語.txt", "hello\n")
        try repo.git("add", "staged 日本語.txt")

        // Unstaged text modification + binary modification + untracked file
        try repo.writeText("tracked.txt", "line1\nline2 modified\nline3\n")
        try repo.writeFile("image.bin", content: Data([0x00, 0x01, 0x02, 0xFE, 0xFD]))
        try repo.writeText("untracked file.txt", "scratch\n")

        let service = GitWorkspaceService()
        let workspace = try await service.inspect(at: repo.rootURL)
        #expect(workspace.branchName == "feature/unicode")

        // Everything not committed (staged + unstaged + untracked)
        let workingTree = try await service.changes(in: workspace, comparison: .uncommitted)
        #expect(!workingTree.hasConflicts)
        #expect(!workingTree.isTruncated)

        let tracked = workingTree.changes.first { $0.path == "tracked.txt" }
        #expect(tracked?.status == .modified)
        #expect(tracked?.additions == 2)
        #expect(tracked?.deletions == 1)
        #expect(tracked?.isBinary == false)

        let binary = workingTree.changes.first { $0.path == "image.bin" }
        #expect(binary?.status == .modified)
        #expect(binary?.isBinary == true)

        let untracked = workingTree.changes.first { $0.path == "untracked file.txt" }
        #expect(untracked?.status == .untracked)
        #expect(workingTree.patch.contains("line2 modified"))
        #expect(workingTree.changes.contains { $0.path == "renamed café.txt" && $0.status == .renamed })
        let patches = GitFilePatch.files(in: workingTree.patch)
        #expect(Set(patches.keys) == ["tracked.txt", "staged 日本語.txt"])
        #expect(patches["tracked.txt"]?.lines.map(\.kind) == [.hunk, .context, .deletion, .addition, .addition])
        #expect(patches["tracked.txt"]?.lines.map(\.number) == [nil, 1, 2, 2, 3])

        #expect(await service.mainBranch(in: workspace) == "main")
        let summary = try await service.summary(at: repo.rootURL)
        #expect(summary == GitSummary(branch: "feature/unicode", files: workingTree.changes.count, additions: 3, deletions: 1))

        // Staged comparison
        let staged = try await service.changes(in: workspace, comparison: .staged)
        let renamed = staged.changes.first { $0.path == "renamed café.txt" }
        #expect(renamed?.status == .renamed)
        #expect(renamed?.oldPath == "rename source.txt")

        let added = staged.changes.first { $0.path == "staged 日本語.txt" }
        #expect(added?.status == .added)
        #expect(added?.additions == 1)

        // Branch comparison against main
        let branch = try await service.changes(in: workspace, comparison: .branch(base: "main"))
        #expect(branch.changes.contains { $0.path == "branch file.txt" && $0.status == .added })
        #expect(branch.changes.contains { $0.path == "tracked.txt" && $0.status == .modified })
    }

    @Test("A repository with no commit shows what waits for its first, and a clean one says so")
    func unbornAndClean() async throws {
        let repo = try TempRepo.create()
        defer { repo.cleanup() }

        try repo.git("init", "-b", "main")
        try repo.writeText("a.txt", "one\n")
        try repo.git("add", "a.txt")
        try repo.writeText("b.txt", "two\n")

        let service   = GitWorkspaceService()
        let workspace = try await service.inspect(at: repo.rootURL)
        let changes   = try await service.changes(in: workspace, comparison: .uncommitted)
        #expect(changes.changes.map(\.path) == ["a.txt", "b.txt"])
        #expect(try await service.summary(at: repo.rootURL) == GitSummary(branch: "main", files: 2, additions: 0, deletions: 0))

        try repo.git("add", ".")
        try repo.git("commit", "-m", "initial")
        #expect(try await service.summary(at: repo.rootURL).isDirty == false)
    }

    @Test("Rejects option-like and invalid base revisions")
    func rejectsOptionLikeRevisions() async throws {
        let repo = try TempRepo.create()
        defer { repo.cleanup() }

        try repo.git("init", "-b", "main")
        try repo.writeText("a.txt", "hello\n")
        try repo.git("add", "a.txt")
        try repo.git("commit", "-m", "initial")

        let service = GitWorkspaceService()
        let workspace = try await service.inspect(at: repo.rootURL)

        let invalidInputs = [
            "",
            "-p",
            "--output=/tmp/should-not-exist",
            "main..HEAD",
            "main branch",
            "main\nHEAD",
        ]
        for candidate in invalidInputs {
            do {
                _ = try await service.changes(in: workspace, comparison: .branch(base: candidate))
                Issue.record("Expected invalidInput for '\(candidate)'")
            } catch {
                guard case .invalidInput = error else {
                    Issue.record("Expected invalidInput for '\(candidate)', got \(error)")
                    return
                }
            }
        }
        #expect(!FileManager.default.fileExists(atPath: "/tmp/should-not-exist"))
    }

    @Test("Truncates oversized patches cleanly without error")
    func truncatesOversizedPatch() async throws {
        let repo = try TempRepo.create()
        defer { repo.cleanup() }

        try repo.git("init", "-b", "main")
        try repo.writeText("big.txt", "seed\n")
        try repo.git("add", "big.txt")
        try repo.git("commit", "-m", "initial")

        let largeContent = String(repeating: "0123456789abcdef🚀\n", count: 500)
        try repo.writeText("big.txt", largeContent)

        let service = GitWorkspaceService(maxPatchBytes: 512)
        let workspace = try await service.inspect(at: repo.rootURL)
        let changeSet = try await service.changes(in: workspace, comparison: .uncommitted)

        #expect(changeSet.isTruncated)
        #expect(changeSet.patch.utf8.count <= 512)
        #expect(!changeSet.patch.isEmpty)
    }

    @Test("Lists primary and linked worktrees read-only")
    func listsWorktrees() async throws {
        let repo = try TempRepo.create()
        defer { repo.cleanup() }

        try repo.git("init", "-b", "main")
        try repo.writeText("file.txt", "hello\n")
        try repo.git("add", "file.txt")
        try repo.git("commit", "-m", "initial")

        let linkedURL = repo.containerURL.appendingPathComponent("linked-wt", isDirectory: true)
        try repo.git("worktree", "add", "-b", "wt-branch", linkedURL.path(percentEncoded: false))

        let service = GitWorkspaceService()
        let workspace = try await service.inspect(at: repo.rootURL)
        let worktrees = try await service.worktrees(in: workspace)

        #expect(worktrees.count == 2)
        #expect(worktrees.first?.isPrimary == true)
        #expect(worktrees.first?.branchName == "main")
        #expect(worktrees.last?.isPrimary == false)
        #expect(worktrees.last?.branchName == "wt-branch")
    }

    @Test("The history says where branches, remotes and worktrees stand, and what is not pushed")
    func readsHistory() async throws {
        let repo = try TempRepo.create()
        defer { repo.cleanup() }

        let remote = repo.containerURL.appendingPathComponent("remote.git").path
        try repo.git("init", "-b", "main")
        try repo.git("commit", "--allow-empty", "-m", "one")
        #expect(try await GitWorkspaceService().history(at: repo.rootURL).commits.map(\.isUnpushed) == [false])

        try repo.git("init", "--bare", remote)
        try repo.git("remote", "add", "origin", remote)
        try repo.git("push", "-u", "origin", "main")
        try repo.git("worktree", "add", "-b", "side", repo.containerURL.appendingPathComponent("linked").path)
        try repo.git(arguments: ["commit", "--allow-empty", "-m", "on side"], cwd: repo.containerURL.appendingPathComponent("linked"))
        try repo.git("commit", "--allow-empty", "-m", "two, with \"quotes\"")
        try repo.git("merge", "--no-ff", "-m", "merge", "side")
        try repo.git("tag", "v1")

        let commits = try await GitWorkspaceService().history(at: repo.rootURL).commits
        #expect(commits.first?.subject == "merge" && commits.first?.parents.count == 2 && commits.first?.isHead == true)
        #expect(commits.first?.refs == [.init(kind: .branch, name: "main"), .init(kind: .tag, name: "v1")])
        #expect(commits.last?.refs == [.init(kind: .remote, name: "origin/main")])
        #expect(commits.first { $0.subject == "on side" }?.refs == [.init(kind: .branch, name: "side", worktree: "linked")])
        #expect(commits.filter { !$0.isUnpushed }.map(\.subject) == ["one"])

        await #expect(throws: GitError.self) { try await GitWorkspaceService().history(at: repo.containerURL) }
    }

    @Test("Pre-cancelled task returns GitError.cancelled")
    func cancelledReadReturnsCancelled() async throws {
        let repo = try TempRepo.create()
        defer { repo.cleanup() }

        try repo.git("init", "-b", "main")
        let service = GitWorkspaceService()

        let task = Task<Void, any Error> {
            _ = try await service.inspect(at: repo.rootURL)
        }
        task.cancel()

        do {
            try await task.value
            Issue.record("Expected cancellation error")
        } catch let error as GitError {
            #expect(error == .cancelled)
        }
    }

    @Test("ViewModel ignores stale read results after comparison switch")
    @MainActor
    func viewModelCancelsStaleReads() async throws {
        nonisolated final class ControlledMockService: GitWorkspaceServing, @unchecked Sendable {
            private let lock = NSLock()
            private var pending: [GitComparison: [CheckedContinuation<Result<GitChangeSet, GitError>, Never>]] = [:]
            private var waiters: [GitComparison: CheckedContinuation<Void, Never>] = [:]
            private let workspace: GitWorkspace

            init(rootURL: URL) {
                self.workspace = GitWorkspace(
                    rootURL: rootURL,
                    commonDirURL: rootURL.appendingPathComponent(".git"),
                    branchName: "main",
                    headCommit: "abc1234",
                    isDetached: false,
                    isUnborn: false
                )
            }

            func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace {
                workspace
            }

            func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree] {
                []
            }

            func mainBranch(in workspace: GitWorkspace) async -> String? {
                "main"
            }

            func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet {
                let result = await withCheckedContinuation { (continuation: CheckedContinuation<Result<GitChangeSet, GitError>, Never>) in
                    lock.lock()
                    pending[comparison, default: []].append(continuation)
                    let waiter = waiters.removeValue(forKey: comparison)
                    lock.unlock()
                    waiter?.resume()
                }
                return try result.get()
            }

            func waitForRequest(_ comparison: GitComparison) async {
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    lock.lock()
                    if pending[comparison]?.isEmpty == false {
                        lock.unlock()
                        continuation.resume()
                    } else {
                        waiters[comparison] = continuation
                        lock.unlock()
                    }
                }
            }

            func resolve(_ comparison: GitComparison, with result: Result<GitChangeSet, GitError>) {
                lock.lock()
                let continuation = pending[comparison]?.isEmpty == false ? pending[comparison]?.removeFirst() : nil
                lock.unlock()
                continuation?.resume(returning: result)
            }
        }

        let root = URL(fileURLWithPath: "/tmp/mock-repo")
        let mock = ControlledMockService(rootURL: root)
        let viewModel = GitChangesViewModel(service: mock)

        viewModel.load(directoryURL: root)
        await mock.waitForRequest(.uncommitted)

        // Switch comparison before the working-tree read completes.
        viewModel.selectComparison(.staged)
        await mock.waitForRequest(.staged)

        let staleSet = GitChangeSet(
            comparison: .uncommitted,
            changes: [
                GitFileChange(path: "stale.txt", oldPath: nil, status: .modified, additions: 1, deletions: 0, isBinary: false)
            ],
            patch: "diff --git a/stale.txt b/stale.txt\n",
            isTruncated: false,
            hasConflicts: false
        )
        let freshSet = GitChangeSet(
            comparison: .staged,
            changes: [
                GitFileChange(path: "fresh.txt", oldPath: nil, status: .added, additions: 2, deletions: 0, isBinary: false)
            ],
            patch: "diff --git a/fresh.txt b/fresh.txt\n",
            isTruncated: false,
            hasConflicts: false
        )

        // Complete the fresh request first, then deliver the stale one.
        mock.resolve(.staged, with: .success(freshSet))
        for _ in 0..<20 where viewModel.changeSet == nil {
            await Task.yield()
        }
        mock.resolve(.uncommitted, with: .success(staleSet))
        for _ in 0..<20 {
            await Task.yield()
        }

        #expect(viewModel.changeSet?.comparison == .staged)
        #expect(viewModel.changeSet?.changes.first?.path == "fresh.txt")
        #expect(viewModel.errorMessage == nil)
    }
}
