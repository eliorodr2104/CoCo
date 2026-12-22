import Foundation
import Testing
@testable import CoCo

struct GitOutputParserTests {

    @Test("Parses normal branch status with spaces, Unicode, rename, conflict, and untracked entries")
    func parseStatusFull() {
        let records = [
            "# branch.oid 1234567890abcdef1234567890abcdef12345678",
            "# branch.head feature/my branch",
            "1 .M N... 100644 100644 100644 aaaaaaa bbbbbbb docs/café notes.md",
            "2 R. N... 100644 100644 100644 ccccccc ddddddd R100 new dir/日本語 file.swift",
            "old dir/legacy name.swift",
            "u UU N... 100644 100644 100644 100644 1111 2222 3333 conflict file.txt",
            "? scratch/untracked 🚀.txt",
        ]
        let data = Data((records.joined(separator: "\0") + "\0").utf8)
        let snapshot = GitOutputParser.parseStatus(data: data)

        #expect(snapshot.branchName == "feature/my branch")
        #expect(snapshot.headCommit == "1234567890abcdef1234567890abcdef12345678")
        #expect(!snapshot.isDetached)
        #expect(!snapshot.isUnborn)
        #expect(snapshot.entries.count == 4)

        #expect(snapshot.entries[0].path == "docs/café notes.md")
        #expect(snapshot.entries[0].indexCode == UInt8(ascii: "."))
        #expect(snapshot.entries[0].worktreeCode == UInt8(ascii: "M"))

        #expect(snapshot.entries[1].isRenamed)
        #expect(snapshot.entries[1].path == "new dir/日本語 file.swift")
        #expect(snapshot.entries[1].oldPath == "old dir/legacy name.swift")

        #expect(snapshot.entries[2].isConflicted)
        #expect(snapshot.entries[2].path == "conflict file.txt")

        #expect(snapshot.entries[3].isUntracked)
        #expect(snapshot.entries[3].path == "scratch/untracked 🚀.txt")
    }

    @Test("Parses unborn branch and detached HEAD headers")
    func parseStatusUnbornAndDetached() {
        let unbornData = Data("# branch.oid (initial)\0# branch.head main\0".utf8)
        let unborn = GitOutputParser.parseStatus(data: unbornData)
        #expect(unborn.isUnborn)
        #expect(!unborn.isDetached)
        #expect(unborn.headCommit == nil)
        #expect(unborn.branchName == "main")

        let detachedData = Data("# branch.oid deadbeef\0# branch.head (detached)\0".utf8)
        let detached = GitOutputParser.parseStatus(data: detachedData)
        #expect(!detached.isUnborn)
        #expect(detached.isDetached)
        #expect(detached.headCommit == "deadbeef")
        #expect(detached.branchName == nil)
    }

    @Test("Parses numstat -z for regular, binary, renamed, and Unicode paths")
    func parseNumstat() {
        let records = [
            "12\t3\tSources/My File.swift",
            "-\t-\tAssets/icon café.png",
            "4\t2\t",
            "old/name with space.md",
            "new/名前.md",
        ]
        let data = Data((records.joined(separator: "\0") + "\0").utf8)
        let entries = GitOutputParser.parseNumstat(data: data)

        #expect(entries.count == 3)
        #expect(entries[0] == .init(path: "Sources/My File.swift", oldPath: nil, additions: 12, deletions: 3, isBinary: false))
        #expect(entries[1] == .init(path: "Assets/icon café.png", oldPath: nil, additions: nil, deletions: nil, isBinary: true))
        #expect(entries[2] == .init(path: "new/名前.md", oldPath: "old/name with space.md", additions: 4, deletions: 2, isBinary: false))
    }

    @Test("Parses name-status -z including renames")
    func parseNameStatus() {
        let records = [
            "M", "README.md",
            "A", "docs/café.md",
            "D", "old.txt",
            "R095", "before name.swift", "after name.swift",
        ]
        let data = Data((records.joined(separator: "\0") + "\0").utf8)
        let entries = GitOutputParser.parseNameStatus(data: data)

        #expect(entries.count == 4)
        #expect(entries[0].status == .modified)
        #expect(entries[0].path == "README.md")
        #expect(entries[1].status == .added)
        #expect(entries[1].path == "docs/café.md")
        #expect(entries[2].status == .deleted)
        #expect(entries[2].path == "old.txt")
        #expect(entries[3].status == .renamed)
        #expect(entries[3].oldPath == "before name.swift")
        #expect(entries[3].path == "after name.swift")
    }

    @Test("Parses worktree list --porcelain -z with primary, locked, detached, and bare entries")
    func parseWorktrees() {
        let records = [
            "worktree /tmp/repo",
            "HEAD aaaaaaa",
            "branch refs/heads/main",
            "",
            "worktree /tmp/repo-wt",
            "HEAD bbbbbbb",
            "detached",
            "locked review in progress",
            "",
            "worktree /tmp/repo-bare",
            "bare",
            "",
        ]
        let data = Data((records.joined(separator: "\0") + "\0").utf8)
        let worktrees = GitOutputParser.parseWorktrees(data: data)

        #expect(worktrees.count == 3)
        #expect(worktrees[0].isPrimary)
        #expect(worktrees[0].branchName == "main")
        #expect(!worktrees[0].isLocked)
        #expect(!worktrees[0].isBare)

        #expect(!worktrees[1].isPrimary)
        #expect(worktrees[1].branchName == nil)
        #expect(worktrees[1].headCommit == "bbbbbbb")
        #expect(worktrees[1].isLocked)

        #expect(!worktrees[2].isPrimary)
        #expect(worktrees[2].isBare)
    }

    @Test("Truncates UTF-8 patch safely on multi-byte scalar boundary")
    func decodePatchTruncation() {
        let input = "ab🚀cd" // 'a'(1) 'b'(1) '🚀'(4) 'c'(1) 'd'(1) = 8 bytes
        let data = Data(input.utf8)

        let full = GitOutputParser.decodePatchUTF8(data: data, maxBytes: 16)
        #expect(!full.isTruncated)
        #expect(full.text == input)

        // Cutting inside the 4-byte emoji (at byte 4) must step back to byte 2.
        let cutInsideEmoji = GitOutputParser.decodePatchUTF8(data: data, maxBytes: 4)
        #expect(cutInsideEmoji.isTruncated)
        #expect(cutInsideEmoji.text == "ab")

        // Cutting right after the emoji (at byte 6) preserves it intact.
        let cutAfterEmoji = GitOutputParser.decodePatchUTF8(data: data, maxBytes: 6)
        #expect(cutAfterEmoji.isTruncated)
        #expect(cutAfterEmoji.text == "ab🚀")
    }
}
