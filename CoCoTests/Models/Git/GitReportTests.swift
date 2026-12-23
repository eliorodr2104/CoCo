import Foundation
import Testing
@testable import CoCo

struct GitReportTests {

    private func report(_ command: String, _ output: String) -> GitReport? {
        GitReport(command: ShellCommand(command), output: output)
    }

    @Test("A status is read in both of Git's forms")
    func status() throws {
        let long = """
        On branch main
        Your branch is ahead of 'origin/main' by 2 commits.
          (use "git push" to publish your local commits)

        Changes to be committed:
          (use "git restore --staged <file>..." to unstage)
        \tnew file:   A.swift

        Changes not staged for commit:
        \tmodified:   Folder/B C.swift

        Untracked files:
        \tnotes.md

        no changes added to commit (use "git add" and/or "git commit -a")
        """
        guard case .status(let status) = try #require(report("cd x && git status", long)) else { return #expect(Bool(false)) }
        #expect(status.branch == "main" && status.upstream == "origin/main" && status.ahead == 2)
        #expect(status.staged == [.init(code: "A", path: "A.swift")])
        #expect(status.changed == [.init(code: "M", path: "Folder/B C.swift")])
        #expect(status.untracked.map(\.path) == ["notes.md"])

        guard case .status(let short) = try #require(report("git status -sb", "## main...origin/main [ahead 1, behind 3]\nMM A.swift\n?? b.md\nUU c.swift")) else { return #expect(Bool(false)) }
        #expect(short.ahead == 1 && short.behind == 3)
        #expect(short.staged.count == 1 && short.changed.count == 1 && short.untracked.count == 1 && short.conflicted.count == 1)
    }

    @Test("A stat says what each file gained and lost, and only a total when its graph is drawn to scale")
    func stat() throws {
        let output = " a.swift | 3 ++-\n b/c.swift | 400 ++++++++++----------\n d.png | Bin 0 -> 12 bytes\n 3 files changed, 202 insertions(+), 201 deletions(-)"
        guard case .changes(let changes) = try #require(report("git diff --stat", output)) else { return #expect(Bool(false)) }
        #expect(changes.files[0].additions == 2 && changes.files[0].deletions == 1)
        #expect(changes.files[1].additions == nil && changes.files[1].total == 400 && changes.files[1].share == 0.5)
        #expect(changes.files[2].total == nil)
        #expect(report("git diff --stat", output)?.summary == "3 files  +202  −201")
    }

    @Test("A whole diff is counted, and one cut in the middle is no report")
    func patch() throws {
        let diff = """
        diff --git a/a.sql b/a.sql
        index 1..2 100644
        --- a/a.sql
        +++ b/a.sql
        @@ -1,3 +1,3 @@
         select 1
        --- a comment
        +-- another
        +select 2
        -select 3
        """
        guard case .changes(let changes) = try #require(report("git diff", diff)) else { return #expect(Bool(false)) }
        #expect(changes.files.map(\.additions) == [2] && changes.files.map(\.deletions) == [2])
        #expect(report("git diff", diff.replacingOccurrences(of: "\n-select 3", with: "")) == nil)
    }

    @Test("Commits are read from one line each and from Git's full form")
    func log() throws {
        guard case .log(let lines) = try #require(report("git log --oneline -2", "3bf9642 (HEAD -> main, tag: v1) Add (new) files\n1a6fbfd (wip) Fix")) else { return #expect(Bool(false)) }
        #expect(lines.map(\.subject) == ["Add (new) files", "(wip) Fix"])
        #expect(lines[0].refs == "HEAD -> main, tag: v1")

        let full = "commit 3bf96421a6fbfd11ae7653bf96421a6fbfd11ae7\nAuthor: Ann Lee <ann@example.com>\nDate:   Wed Dec 23 16:47:26 2026 +0100\n\n    Add files\n\n    Why it is so.\n"
        guard case .log(let commits) = try #require(report("git log", full)) else { return #expect(Bool(false)) }
        #expect(commits == [.init(hash: "3bf9642", subject: "Add files", refs: nil, author: "Ann Lee", date: "Dec 23, 2026")])
    }

    @Test("Commits, branches and remotes say what they did", arguments: [
        ("git add -A && git commit -m x", "[main 7d20c4e] Drop tokens\n 2 files changed, 3 insertions(+)", "main · 7d20c4e"),
        ("git switch -c new", "Switched to a new branch 'new'", "new branch new"),
        ("git checkout main", "Already on 'main'\nYour branch is up to date with 'origin/main'.", "main"),
        ("git branch", "  dev\n* main\n", "main"),
        ("git push", "To github.com:a/b.git\n   1a6fbfd..3bf9642  main -> main", "main → main"),
        ("git push -u origin x", "remote: hi\nTo github.com:a/b.git\n * [new branch]      x -> x\nbranch 'x' set up to track 'origin/x'.", "x → x"),
        ("git pull", "Already up to date.", "up to date"),
        ("git commit -m x && git push", "[main 7d20c4e] Drop\n 1 file changed, 1 insertion(+)\nTo github.com:a/b.git\n   1a6fbfd..7d20c4e  main -> main", "main · 7d20c4e · pushed"),
        ("git commit -m x && git push", "To github.com:a/b.git\n   1a6fbfd..7d20c4e  main -> main\n[main 7d20c4e] Drop\n 1 file changed, 1 insertion(+)", "main · 7d20c4e · pushed"),
        ("git worktree list", "/a/repo   3bf9642 [main]\n/a/b c  1a6fbfd (detached HEAD) locked", "2 worktrees"),
    ])
    func summaries(command: String, output: String, summary: String) {
        #expect(report(command, output)?.summary == summary)
    }

    @Test("What is not understood is left as it is", arguments: [
        ("git status", "fatal: not a git repository"),
        ("git status && swift build", "On branch main\nBuild complete!"),
        ("git log --pretty=%an", "Ann Lee"),
        ("git stash", "Saved working directory"),
        ("swift build", "On branch main"),
        ("git diff", ""),
    ])
    func unknown(command: String, output: String) {
        #expect(report(command, output) == nil)
    }
}
