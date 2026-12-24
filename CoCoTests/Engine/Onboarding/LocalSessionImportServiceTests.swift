import Foundation
import Testing
@testable import CoCo

struct LocalSessionImportServiceTests {

    @Test("Sanitizes SSH, HTTPS with credentials, trailing .git, and blank remote URLs")
    func sanitizesGitRemoteURLs() {
        #expect(
            LocalSessionImportService.sanitizeGitRemoteURL("git@github.com:org/repo.git")
                == "github.com/org/repo"
        )
        #expect(
            LocalSessionImportService.sanitizeGitRemoteURL("https://user:secret@github.com/org/repo.git")
                == "github.com/org/repo"
        )
        #expect(
            LocalSessionImportService.sanitizeGitRemoteURL("  https://token@gitlab.example.com/group/app  ")
                == "gitlab.example.com/group/app"
        )
        #expect(
            LocalSessionImportService.sanitizeGitRemoteURL("git@github.com:org/bare")
                == "github.com/org/bare"
        )
        #expect(LocalSessionImportService.sanitizeGitRemoteURL("   ") == nil)
        #expect(LocalSessionImportService.sanitizeGitRemoteURL("not-a-valid-url") == nil)
    }

    @Test("The latest Codex sessions are found however many older ones the disk gives first")
    func findsTheLatestSessions() throws {
        let fm   = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("coco-import-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: home) }
        let sessions = home.appendingPathComponent(".codex/sessions/2026/12/22", isDirectory: true)
        let recent   = home.appendingPathComponent("Recent", isDirectory: true)
        let old      = home.appendingPathComponent("Old", isDirectory: true)
        for folder in [sessions, recent, old] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }

        // Twenty of 300, spread over them: some come late in whatever order the disk gives them.
        for index in 0 ..< 300 {
            let isRecent = index.isMultiple(of: 15)
            let file     = sessions.appendingPathComponent(String(format: "rollout-%03d.jsonl", index))
            try Data(#"{"payload":{"cwd":"\#((isRecent ? recent : old).path)"}}"#.utf8).write(to: file)
            try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: isRecent ? 0 : -86_400)], ofItemAtPath: file.path)
        }
        let found = LocalSessionImportService.discover(homeDirectory: home)
        #expect(found.first { $0.name == "Recent" }?.recentSessionCount == 20)
    }

    @Test("Discovers synthetic Claude Code, Codex, and developer folders sorted by session count")
    func discoversSyntheticProjects() throws {
        let fm = FileManager.default
        let tempHome = fm.temporaryDirectory
            .appendingPathComponent("coco-import-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempHome) }

        // Create workspace directories.
        let claudeRepo = tempHome.appendingPathComponent("Projects/ClaudeApp", isDirectory: true)
        let codexRepo = tempHome.appendingPathComponent("Developer/CodexTool", isDirectory: true)
        let plainRepo = tempHome.appendingPathComponent("Code/PlainLib", isDirectory: true)
        let ignoredFolder = tempHome.appendingPathComponent("Code/NotAProject", isDirectory: true)
        let uuidWorkspace = tempHome.appendingPathComponent("WorkerWorkspaces/70E9BD86-66FD-47F8-BF6A-1F9D20BCEF3C", isDirectory: true)

        for folder in [claudeRepo, codexRepo, plainRepo, ignoredFolder, uuidWorkspace] {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }

        // Add project markers and git origin config with embedded credentials.
        let claudeGitDir = claudeRepo.appendingPathComponent(".git", isDirectory: true)
        try fm.createDirectory(at: claudeGitDir, withIntermediateDirectories: true)
        try Data(
            """
            [remote "origin"]
                url = https://alice:supersecret@github.com/acme/claude-app.git
            """.utf8
        ).write(to: claudeGitDir.appendingPathComponent("config"))

        try Data("{}".utf8).write(to: codexRepo.appendingPathComponent("package.json"))
        try Data("// swift-tools-version: 6.0".utf8).write(to: plainRepo.appendingPathComponent("Package.swift"))

        // Synthetic Claude Code sessions (2 sessions -> highest count).
        let claudeSessionsDir = tempHome.appendingPathComponent(".claude/projects/encoded-app", isDirectory: true)
        try fm.createDirectory(at: claudeSessionsDir, withIntermediateDirectories: true)
        let claudeLine1 = """
        {"cwd":"\(claudeRepo.path)","type":"user","message":{"content":"Fix layout overlap"}}
        """
        let claudeLine2 = """
        {"cwd":"\(claudeRepo.path)","type":"user","message":{"content":"Add unit tests"}}
        """
        try Data((claudeLine1 + "\n").utf8).write(to: claudeSessionsDir.appendingPathComponent("s1.jsonl"))
        try Data((claudeLine2 + "\n").utf8).write(to: claudeSessionsDir.appendingPathComponent("s2.jsonl"))

        // Ephemeral UUID-named worker directory must be ignored.
        let uuidSessionsDir = tempHome.appendingPathComponent(".claude/projects/encoded-uuid", isDirectory: true)
        try fm.createDirectory(at: uuidSessionsDir, withIntermediateDirectories: true)
        let uuidLine = """
        {"cwd":"\(uuidWorkspace.path)","type":"user","message":{"content":"Temp worker"}}
        """
        try Data((uuidLine + "\n").utf8).write(to: uuidSessionsDir.appendingPathComponent("w1.jsonl"))

        // Synthetic Codex session (1 session).
        let codexSessionsDir = tempHome.appendingPathComponent(".codex/sessions/2026/12/22", isDirectory: true)
        try fm.createDirectory(at: codexSessionsDir, withIntermediateDirectories: true)
        let codexLine = """
        {"payload":{"cwd":"\(codexRepo.path)"}}
        """
        try Data((codexLine + "\n").utf8).write(to: codexSessionsDir.appendingPathComponent("rollout.jsonl"))

        let discovered = LocalSessionImportService.discover(homeDirectory: tempHome, maxResults: 10)

        #expect(discovered.count == 3)
        #expect(discovered[0].name == "ClaudeApp")
        #expect(discovered[0].source == .claudeCode)
        #expect(discovered[0].recentSessionCount == 2)
        #expect(discovered[0].gitRemote == "github.com/acme/claude-app")
        #expect(!discovered[0].recentSessionTitles.isEmpty)

        #expect(discovered[1].name == "CodexTool")
        #expect(discovered[1].source == .codex)
        #expect(discovered[1].recentSessionCount == 1)

        #expect(discovered[2].name == "PlainLib")
        #expect(discovered[2].source == .developerFolder)
        #expect(discovered[2].recentSessionCount == 0)
    }
}
