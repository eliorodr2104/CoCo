#if DEBUG && os(macOS)
import Foundation

/// A made-up checkout behind the Debug menu's sample workspace. No Git runs, and nothing is read from disk: a
/// worktree added to it, or removed, is only in its list.
actor DebugGit: GitWorkspaceServing {

    let root: URL
    private var checkouts: [(worktree: GitWorktree, state: GitSummary?)]

    init(root: URL) {
        func checkout(_ name: String?, _ folder: String, _ head: String, isLocked: Bool = false) -> GitWorktree {
            GitWorktree(
                path      : folder.isEmpty ? root : root.deletingLastPathComponent().appending(path: folder),
                branchName: name,
                headCommit: head,
                isLocked  : isLocked,
                isBare    : false,
                isPrimary : folder.isEmpty
            )
        }
        self.root = root
        checkouts = [
            (checkout(Self.branch, "", "7d20c4e"), Self.summary),
            (checkout("token-timer", "tokens-timer", "9be51aa"), GitSummary(branch: "token-timer", files: 2, additions: 14, deletions: 3)),
            (checkout("fix/keychain-prompt", "tokens-fix-keychain-prompt", "b81f0d3"), GitSummary(branch: "fix/keychain-prompt", files: 0, additions: 0, deletions: 0)),
            (checkout("release/0.4", "tokens-release", "11ae765", isLocked: true), GitSummary(branch: "release/0.4", files: 0, additions: 0, deletions: 0)),
            (checkout(nil, "tokens-bisect", "fe064ee"), nil),
        ]
    }

    /// What is not committed in it, as the toolbar counts it.
    static var summary: GitSummary {
        let files = Self.files(uncommitted, isBinaryToo: true)
        return GitSummary(
            branch   : branch,
            files    : files.count,
            additions: files.reduce(0) { $0 + ($1.additions ?? 0) },
            deletions: files.reduce(0) { $0 + ($1.deletions ?? 0) }
        )
    }

    func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace {
        GitWorkspace(
            rootURL     : root,
            commonDirURL: root,
            branchName  : Self.branch,
            headCommit  : "7d20c4e",
            isDetached  : false,
            isUnborn    : false
        )
    }

    func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree] { checkouts.map(\.worktree) }

    func history(at directoryURL: URL) async throws(GitError) -> GitHistory { Self.history }

    func summary(at directoryURL: URL) async throws(GitError) -> GitSummary {
        guard let state = checkouts.first(where: { $0.worktree.path == directoryURL })?.state else {
            throw .invalidInput("Directory does not exist: \(directoryURL.path)")
        }
        return state
    }

    func add(_ worktree: GitNewWorktree, to workspace: GitWorkspace) async throws(GitError) {
        guard !checkouts.contains(where: { $0.worktree.branchName == worktree.branch }) else {
            throw .commandFailed(exitCode: 255, detail: "fatal: a branch named '\(worktree.branch)' already exists")
        }
        checkouts.append((
            GitWorktree(path: worktree.folder, branchName: worktree.branch, headCommit: "7d20c4e", isLocked: false, isBare: false, isPrimary: false),
            GitSummary(branch: worktree.branch, files: 0, additions: 0, deletions: 0)
        ))
    }

    func remove(_ worktree: GitWorktree, from workspace: GitWorkspace) async throws(GitError) {
        checkouts.removeAll { $0.worktree.id == worktree.id }
    }

    func mainBranch(in workspace: GitWorkspace) async -> String? { "main" }

    func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet {
        let patch = switch comparison {
        case .uncommitted: Self.uncommitted
        case .staged:      Self.readme
        case .branch:      Self.uncommitted + Self.committed
        }
        return GitChangeSet(
            comparison  : comparison,
            changes     : Self.files(patch, isBinaryToo: comparison != .staged),
            patch       : patch,
            isTruncated : false,
            hasConflicts: false
        )
    }

    // MARK: - Contents

    private static let branch = "expire-tokens"

    /// Three branches beside the main one: this chat's, one that was merged, and one that waits.
    private static let history: GitHistory = {
        func commit(_ hash: String, _ parents: [String], _ subject: String, by author: String = "Ada", hours: Double, _ refs: [GitHistory.Ref] = []) -> GitHistory.Commit {
            .init(hash: hash, parents: parents, subject: subject, refs: refs, author: author, date: Date(timeIntervalSinceNow: -hours * 3600))
        }
        var commits = [
            commit("7d20c4e", ["a4c19b7"], "Drop expired tokens on read", hours: 0.4, [.init(kind: .branch, name: branch)]),
            commit("a4c19b7", ["3bf9642"], "Name why a token is refused", hours: 2),
            commit("9be51aa", ["1a6fbfd"], "Try a timer for the store", by: "Lin", hours: 5, [.init(kind: .branch, name: "token-timer", worktree: "tokens-timer")]),
            commit("3bf9642", ["1a6fbfd", "c40d7e2"], "Merge branch 'code-fences'", hours: 21, [.init(kind: .branch, name: "main"), .init(kind: .remote, name: "origin/main")]),
            commit("c40d7e2", ["5e90a1c"], "Name the language of a code fence", by: "Lin", hours: 23),
            commit("b81f0d3", ["1a6fbfd"], "Ask for the keychain once", by: "Noor", hours: 26, [.init(kind: .branch, name: "fix/keychain-prompt", worktree: "tokens-fix-keychain-prompt")]),
            commit("5e90a1c", ["11ae765"], "Read a fence to its end", by: "Lin", hours: 30),
            commit("1a6fbfd", ["11ae765"], "Modernize agent rows and code blocks", hours: 49),
            commit("11ae765", ["fe064ee"], "Record memory profiling root causes", hours: 74, [.init(kind: .tag, name: "v0.4"), .init(kind: .branch, name: "release/0.4", worktree: "tokens-release")]),
            commit("fe064ee", ["fc1adbc"], "Cover multi-quote delivery", by: "Noor", hours: 98, [.init(kind: .worktree, name: "tokens-bisect")]),
            commit("fc1adbc", ["01a1f5f"], "Lift several quotes into one card", hours: 121),
            commit("01a1f5f", ["61b4da2"], "Measure a release build", hours: 170),
        ]
        commits[0].isHead = true
        for index in 0 ... 2 { commits[index].isUnpushed = true }
        return GitHistory(commits)
    }()

    private static func files(_ patch: String, isBinaryToo: Bool) -> [GitFileChange] {
        let files = GitFilePatch.files(in: patch).sorted { $0.key < $1.key }.map { path, patch in
            let additions = patch.lines.count { $0.kind == .addition }
            let deletions = patch.lines.count { $0.kind == .deletion }
            let isWhole   = !patch.lines.contains { $0.kind == .context }
            return GitFileChange(
                path     : path,
                oldPath  : nil,
                status   : isWhole && deletions == 0 ? .added : isWhole && additions == 0 ? .deleted : .modified,
                additions: additions,
                deletions: deletions,
                isBinary : false
            )
        }
        guard isBinaryToo else { return files }

        return files + [GitFileChange(path: "Assets/logo.png", oldPath: nil, status: .modified, additions: nil, deletions: nil, isBinary: true)]
    }

    /// An empty line of a patch has the sign of one that did not change.
    private static func patch(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false).map { $0.isEmpty ? " " : $0 }.joined(separator: "\n") + "\n"
    }

    private static let readme = patch("""
        diff --git a/README.md b/README.md
        --- a/README.md
        +++ b/README.md
        @@ -12,5 +12,6 @@ ## Tokens

         Every account has one token at most.
        -Expired ones are swept away by a timer.
        +Expired ones are dropped the next time they are asked for.
        +Nothing runs in the background.

         ## Tests
        """)

    private static let uncommitted = readme + patch("""
        diff --git a/Sources/Store/TokenStore.swift b/Sources/Store/TokenStore.swift
        --- a/Sources/Store/TokenStore.swift
        +++ b/Sources/Store/TokenStore.swift
        @@ -1,9 +1,8 @@
         import Foundation
        -import Combine

         /// Keeps one token for each account.
         actor TokenStore {

        -    private var timer: AnyCancellable?
             private var tokens: [Account.ID: Token] = [:]
        +    private let now: @Sendable () -> Date

        @@ -24,14 +23,19 @@ actor TokenStore {
             /// The token of `account`, or nil once it has expired.
        -    func token(for account: Account) -> Token? {
        -        tokens[account.id]
        +    func token(for account: Account) async throws(TokenError) -> Token? {
        +        guard let token = tokens[account.id] else { return nil }
        +
        +        if token.expiresAt < now() {
        +            tokens.removeValue(forKey: account.id) // One entry for each account, so there is nothing else to clean up here, however many there are.
        +            return nil
        +        }
        +        return token
             }

             func save(_ token: Token, for account: Account) {
                 tokens[account.id] = token
             }
        @@ -61,10 +65,6 @@ actor TokenStore {
             var count: Int { tokens.count }

        -    private func sweep() {
        -        tokens = tokens.filter { _, token in token.expiresAt > .now && !token.isRevoked && token.scopes.isSuperset(of: requiredScopes) }
        -    }
        -
             private func encode(_ token: Token) throws -> Data {
        -        try JSONEncoder().encode(token)
        +        try encoder.encode(token)
             }
        diff --git a/Sources/Store/TokenTimer.swift b/Sources/Store/TokenTimer.swift
        --- a/Sources/Store/TokenTimer.swift
        +++ /dev/null
        @@ -1,7 +0,0 @@
        -import Combine
        -
        -/// Calls back every minute.
        -enum TokenTimer {
        -
        -    static let interval = 60.0
        -}
        diff --git a/Sources/Views/AccountRow.swift b/Sources/Views/AccountRow.swift
        --- a/Sources/Views/AccountRow.swift
        +++ b/Sources/Views/AccountRow.swift
        @@ -8,7 +8,7 @@ struct AccountRow: View {
             var body: some View {
                 HStack {
        -            Text(account.name)
        +            Text(account.name).lineLimit(1)
                     Spacer()
                     status
                 }
        @@ -31,5 +31,8 @@ struct AccountRow: View {
             private var status: some View {
        -        Circle().fill(token == nil ? .red : .green)
        +        Label(token == nil ? "Signed out" : "Signed in", systemImage: token == nil ? "person.slash" : "person.fill.checkmark")
        +            .labelStyle(.iconOnly)
        +            .foregroundStyle(token == nil ? .secondary : .primary)
        +            .help(token.map { "Until \\($0.expiresAt.formatted(date: .abbreviated, time: .shortened))" } ?? "Sign in again from the settings")
             }
         }
        diff --git a/Tests/TokenStoreTests.swift b/Tests/TokenStoreTests.swift
        --- /dev/null
        +++ b/Tests/TokenStoreTests.swift
        @@ -0,0 +1,11 @@
        +import Testing
        +
        +struct TokenStoreTests {
        +
        +    @Test func dropsExpiredOnes() async throws {
        +        let store = TokenStore(now: { .distantFuture })
        +        await store.save(.sample, for: .sample)
        +        #expect(try await store.token(for: .sample) == nil)
        +        #expect(await store.count == 0)
        +    }
        +}
        """)

    private static let committed = patch("""
        diff --git a/Sources/Store/TokenError.swift b/Sources/Store/TokenError.swift
        --- /dev/null
        +++ b/Sources/Store/TokenError.swift
        @@ -0,0 +1,4 @@
        +enum TokenError: Error {
        +
        +    case notSignedIn
        +}
        """)
}
#endif
