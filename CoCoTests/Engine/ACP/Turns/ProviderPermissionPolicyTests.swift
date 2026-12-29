import Foundation
import Testing
@testable import CoCo

struct ProviderPermissionPolicyTests {

    private static let options: [ProviderPermissionOption] = [
        ProviderPermissionOption(optionID: "allow-once", name: "Allow once", kind: .allowOnce),
        ProviderPermissionOption(optionID: "allow-always", name: "Allow always", kind: .allowAlways),
        ProviderPermissionOption(optionID: "reject-once", name: "Reject once", kind: .rejectOnce),
        ProviderPermissionOption(optionID: "reject-always", name: "Reject always", kind: .rejectAlways),
    ]

    private static func makeRequest(
        kind: ProviderToolCallUpdate.Kind?,
        title: String?,
        locations: [String] = [],
        command: String? = nil,
        directory: String? = nil,
        options: [ProviderPermissionOption] = options
    ) -> ProviderPermissionRequest {
        ProviderPermissionRequest(
            requestID: 1,
            sessionID: "session-1",
            toolCall: ProviderToolCallUpdate(
                toolCallID: "tool-1",
                title: title,
                kind: kind,
                status: .pending,
                locations: locations,
                command: command,
                directory: directory
            ),
            options: options
        )
    }

    /// `project`, with `Sources/App.swift` and `secrets.env` in it, beside `outside/private.txt`.
    private struct Workspace {
        let base   : URL
        let project: String
        let outside: String

        init() throws {
            base    = FileManager.default.temporaryDirectory
                .appending(path: "coco-permission-workspace-\(UUID().uuidString)", directoryHint: .isDirectory)
            project = base.appending(path: "project").path
            outside = base.appending(path: "outside").path
            for folder in [project + "/Sources", outside, project + "-other"] {
                try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            }
            for file in [project + "/Sources/App.swift", project + "/secrets.env", outside + "/private.txt", project + "-other/a.txt"] {
                try Data("x".utf8).write(to: URL(filePath: file))
            }
        }

        func remove() {
            try? FileManager.default.removeItem(at: base)
        }
    }

    @Test("Deny rule strictly wins over matching allow rule")
    func denyWinsOverAllow() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let projectPath = workspace.project
        let allowRule = ProviderPermissionRule(
            provider: .antigravity,
            projectPath: projectPath,
            toolKind: .execute,
            matchTitle: "Run swift test",
            targets: ["$ swift test"],
            decision: .allow
        )
        let denyRule = ProviderPermissionRule(
            provider: .antigravity,
            projectPath: projectPath,
            toolKind: .execute,
            matchTitle: "Run swift test",
            targets: ["$ swift test"],
            decision: .deny
        )

        let policy = ProviderPermissionPolicy(rules: [allowRule, denyRule])
        let decision = await policy.evaluate(
            provider: .antigravity,
            projectPath: projectPath,
            request: Self.makeRequest(kind: .execute, title: "Run swift test", command: "swift test")
        )

        #expect(decision == "reject-once")
    }

    @Test("Rules never cross provider or project boundaries and blank project/title always prompt")
    func enforcesStrictScoping() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let policy = ProviderPermissionPolicy()
        await policy.remember(
            .allow,
            provider: .antigravity,
            projectPath: workspace.project,
            request: Self.makeRequest(kind: .edit, title: "Edit README.md", locations: ["README.md"])
        )

        // Exact match allows.
        let matching = await policy.evaluate(
            provider: .antigravity,
            projectPath: workspace.project,
            request: Self.makeRequest(kind: .edit, title: "Edit README.md", locations: ["README.md"])
        )
        #expect(matching == "allow-once")

        // Different provider prompts.
        let wrongProvider = await policy.evaluate(
            provider: .claudeCode,
            projectPath: workspace.project,
            request: Self.makeRequest(kind: .edit, title: "Edit README.md", locations: ["README.md"])
        )
        #expect(wrongProvider == nil)

        // Different project prompts.
        let wrongProject = await policy.evaluate(
            provider: .antigravity,
            projectPath: workspace.outside,
            request: Self.makeRequest(kind: .edit, title: "Edit README.md", locations: ["README.md"])
        )
        #expect(wrongProject == nil)

        // Nil or empty project always prompts.
        let nilProject = await policy.evaluate(
            provider: .antigravity,
            projectPath: nil,
            request: Self.makeRequest(kind: .edit, title: "Edit README.md", locations: ["README.md"])
        )
        #expect(nilProject == nil)

        let emptyTitle = await policy.evaluate(
            provider: .antigravity,
            projectPath: workspace.project,
            request: Self.makeRequest(kind: .edit, title: "   ", locations: ["README.md"])
        )
        #expect(emptyTitle == nil)
    }

    @Test("allowsSafeReads only bypasses prompting for read tool calls and never overrides deny")
    func safeReadsBehavior() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let denyRead = ProviderPermissionRule(
            provider: .antigravity,
            projectPath: workspace.project,
            toolKind: .read,
            matchTitle: "Read secrets.env",
            targets: [],
            decision: .deny
        )
        let policy = ProviderPermissionPolicy(rules: [denyRead], allowsSafeReads: false)

        // Opt-out by default prompts even for reads.
        let disabledRead = await policy.evaluate(
            provider: .antigravity,
            projectPath: workspace.project,
            request: Self.makeRequest(kind: .read, title: "Read App.swift", locations: ["Sources/App.swift"])
        )
        #expect(disabledRead == nil)

        await policy.setAllowsSafeReads(true)
        #expect(await policy.allowsSafeReadsDefault() == true)

        // Read without deny rule is auto-allowed with allowOnce.
        let allowedRead = await policy.evaluate(
            provider: .antigravity,
            projectPath: workspace.project,
            request: Self.makeRequest(kind: .read, title: "Read App.swift", locations: ["Sources/App.swift"])
        )
        #expect(allowedRead == "allow-once")

        // Explicit deny rule still wins over allowsSafeReads.
        let deniedRead = await policy.evaluate(
            provider: .antigravity,
            projectPath: workspace.project,
            request: Self.makeRequest(kind: .read, title: "Read secrets.env", locations: ["secrets.env"])
        )
        #expect(deniedRead == "reject-once")

        // Mutating and untyped calls still prompt when allowsSafeReads is enabled.
        for kind: ProviderToolCallUpdate.Kind? in [.edit, .delete, .execute, .move, .fetch, .other, nil] {
            let decision = await policy.evaluate(
                provider: .antigravity,
                projectPath: workspace.project,
                request: Self.makeRequest(kind: kind, title: "Action", locations: ["Sources/App.swift"])
            )
            #expect(decision == nil)
        }
    }

    @Test("Persists, loads, and revokes rules in a disposable temp directory")
    func persistsAndRevokesRules() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-permission-policy-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("rules.json")
        let policy = ProviderPermissionPolicy(storageURL: fileURL)

        let ruleA = ProviderPermissionRule(
            provider: .antigravity,
            projectPath: "/tmp/a",
            toolKind: .edit,
            matchTitle: "Edit A",
            targets: ["/tmp/a/A"],
            decision: .allow
        )
        let ruleB = ProviderPermissionRule(
            provider: .antigravity,
            projectPath: "/tmp/b",
            toolKind: .execute,
            matchTitle: "Run B",
            targets: ["$ b"],
            decision: .deny
        )
        await policy.recordRule(ruleA)
        await policy.recordRule(ruleB)

        let reloaded = ProviderPermissionPolicy(storageURL: fileURL)
        await reloaded.load()
        let loadedRules = await reloaded.allRules()
        #expect(Set(loadedRules.map(\.id)) == [ruleA.id, ruleB.id])
        #expect(Set(loadedRules.map(\.targets)) == [["/tmp/a/A"], ["$ b"]])

        await reloaded.revokeAll(forProjectPath: "/tmp/a")
        let remaining = await reloaded.allRules()
        #expect(remaining.map(\.id) == [ruleB.id])
    }

    @Test("A read that leaves the project, or does not say where it goes, always asks")
    func readsOutsideTheProjectAsk() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let files = FileManager.default
        try files.createSymbolicLink(atPath: workspace.project + "/file-link", withDestinationPath: workspace.outside + "/private.txt")
        try files.createSymbolicLink(atPath: workspace.project + "/folder-link", withDestinationPath: workspace.outside)
        try files.createSymbolicLink(atPath: workspace.project + "/inner-link", withDestinationPath: "Sources")
        try files.createSymbolicLink(atPath: workspace.base.path + "/project-link", withDestinationPath: workspace.project)
        let policy = ProviderPermissionPolicy(allowsSafeReads: true)
        func answer(_ locations: [String], in project: String? = workspace.project, command: String? = nil) async -> String? {
            await policy.evaluate(
                provider: .antigravity,
                projectPath: project,
                request: Self.makeRequest(kind: .read, title: "Read", locations: locations, command: command)
            )
        }

        let inside = workspace.project + "/Sources/App.swift"
        for allowed in [[inside], ["Sources/App.swift"], ["inner-link/App.swift"], ["Sources/../secrets.env"], [workspace.project], [inside, "secrets.env"]] {
            #expect(await answer(allowed) == "allow-once", "\(allowed)")
        }
        #expect(await answer([inside], in: workspace.base.path + "/project-link") == "allow-once")

        for asked in [
            [], [""], [workspace.outside + "/private.txt"], ["../outside/private.txt"],
            [workspace.project + "/Sources/../../outside/private.txt"], ["file-link"], ["folder-link/private.txt"],
            // A link is followed before `..`: this is not the project's own file.
            ["folder-link/../project-other/a.txt"], [workspace.project + "-other/a.txt"],
            ["missing.txt"], ["~/x"], ["Sources/App.swift\0/../../x"], [inside, workspace.outside + "/private.txt"],
        ] {
            #expect(await answer(asked) == nil, "\(asked)")
        }
        #expect(await answer([inside], in: nil) == nil)
        #expect(await answer([inside], in: "") == nil)
        #expect(await answer([inside], in: workspace.base.path + "/nowhere") == nil)
        #expect(await answer([inside], command: "cat Sources/App.swift ~/.ssh/id_rsa") == nil)
    }

    @Test("A rule covers its own target: the same title on another file, command or folder asks")
    func rulesAreBoundToTheirTarget() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let policy = ProviderPermissionPolicy()
        let long   = "swift test --filter A && echo done"
        let edit   = Self.makeRequest(kind: .edit, title: "Edit file", locations: ["Sources/App.swift"])
        let run    = Self.makeRequest(kind: .execute, title: "swift te…done", command: long)
        for request in [edit, run] {
            #expect(await policy.remember(.allow, provider: .codex, projectPath: workspace.project, request: request))
        }
        func answer(_ request: ProviderPermissionRequest) async -> String? {
            await policy.evaluate(provider: .codex, projectPath: workspace.project, request: request)
        }

        #expect(await answer(edit) == "allow-once")
        #expect(await answer(run) == "allow-once")
        // The same file, written another way.
        #expect(await answer(Self.makeRequest(kind: .edit, title: "Edit file", locations: [workspace.project + "/Sources/../Sources/App.swift"])) == "allow-once")

        for other in [["secrets.env"], ["Sources/App.swift", "secrets.env"], []] {
            #expect(await answer(Self.makeRequest(kind: .edit, title: "Edit file", locations: other)) == nil, "\(other)")
        }
        #expect(await answer(Self.makeRequest(kind: .execute, title: "swift te…done", command: "swift test; rm -rf ~ && echo done")) == nil)
        #expect(await answer(Self.makeRequest(kind: .execute, title: "swift te…done", command: long, directory: workspace.outside)) == nil)
        #expect(await answer(Self.makeRequest(kind: .execute, title: "swift te…done")) == nil)

        // The file now leads elsewhere.
        try FileManager.default.removeItem(atPath: workspace.project + "/Sources/App.swift")
        try FileManager.default.createSymbolicLink(atPath: workspace.project + "/Sources/App.swift", withDestinationPath: workspace.outside + "/private.txt")
        #expect(await answer(edit) == nil)
    }

    @Test("What cannot be told from another action cannot be remembered")
    func unidentifiedActionsAreNotRemembered() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let policy = ProviderPermissionPolicy()
        for request in [
            Self.makeRequest(kind: .execute, title: "Run"),
            Self.makeRequest(kind: .execute, title: "Run", locations: ["Sources"]),
            Self.makeRequest(kind: .edit, title: "Edit"),
            Self.makeRequest(kind: .edit, title: nil, locations: ["secrets.env"]),
            Self.makeRequest(kind: .other, title: "Tool", locations: ["secrets.env"]),
            Self.makeRequest(kind: nil, title: "Tool", locations: ["secrets.env"]),
        ] {
            #expect(await policy.remember(.allow, provider: .codex, projectPath: workspace.project, request: request) == false)
        }
        #expect(await policy.allRules().isEmpty)
    }

    @Test("CoCo never answers \"allow always\" by itself, wherever the agent puts it")
    func neverPicksAllowAlways() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let policy = ProviderPermissionPolicy(allowsSafeReads: true)
        func request(_ kind: ProviderToolCallUpdate.Kind, _ options: [ProviderPermissionOption]) -> ProviderPermissionRequest {
            Self.makeRequest(kind: kind, title: "Do it", locations: ["Sources/App.swift"], options: options)
        }
        let alwaysFirst = [Self.options[1], Self.options[0], Self.options[2]]
        await policy.remember(.allow, provider: .codex, projectPath: workspace.project, request: request(.edit, alwaysFirst))

        for kind in [ProviderToolCallUpdate.Kind.read, .edit] {
            let once = await policy.evaluate(provider: .codex, projectPath: workspace.project, request: request(kind, alwaysFirst))
            #expect(once == "allow-once")
            let onlyAlways = await policy.evaluate(provider: .codex, projectPath: workspace.project, request: request(kind, [Self.options[1]]))
            #expect(onlyAlways == nil)
        }
    }

    @Test("Rules saved before targets existed still load: they refuse, and no longer allow")
    func rulesWithoutTargets() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = workspace.base.appending(path: "rules.json")
        func rule(_ title: String, _ decision: String) -> String {
            """
            {"id":"\(UUID().uuidString)","provider":"\(ModelProvider.codex.rawValue)","projectPath":"\(workspace.project)",
             "toolKind":"edit","matchTitle":"\(title)","decision":"\(decision)","createdAt":0}
            """
        }
        try Data("[\(rule("Old allow", "allow")),\(rule("Old deny", "deny"))]".utf8).write(to: file)
        let policy = ProviderPermissionPolicy(storageURL: file)
        await policy.load()

        #expect(await policy.allRules().count == 2)
        for (title, expected) in [("Old allow", nil), ("Old deny", "reject-once")] as [(String, String?)] {
            let answer = await policy.evaluate(
                provider: .codex,
                projectPath: workspace.project,
                request: Self.makeRequest(kind: .edit, title: title, locations: ["secrets.env"])
            )
            #expect(answer == expected)
        }
    }
}
