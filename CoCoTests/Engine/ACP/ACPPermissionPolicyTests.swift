import Foundation
import Testing
@testable import CoCo

struct ACPPermissionPolicyTests {

    private static let options: [ACPPermissionOption] = [
        ACPPermissionOption(optionID: "allow-once", name: "Allow once", kind: .allowOnce),
        ACPPermissionOption(optionID: "allow-always", name: "Allow always", kind: .allowAlways),
        ACPPermissionOption(optionID: "reject-once", name: "Reject once", kind: .rejectOnce),
        ACPPermissionOption(optionID: "reject-always", name: "Reject always", kind: .rejectAlways),
    ]

    private static func makeRequest(
        kind: ACPToolCallUpdate.Kind?,
        title: String?
    ) -> ACPPermissionRequest {
        ACPPermissionRequest(
            requestID: 1,
            sessionID: "session-1",
            toolCall: ACPToolCallUpdate(
                toolCallID: "tool-1",
                title: title,
                kind: kind,
                status: .pending
            ),
            options: options
        )
    }

    @Test("Deny rule strictly wins over matching allow rule")
    func denyWinsOverAllow() async {
        let projectPath = "/tmp/workspace-a"
        let allowRule = ACPPermissionRule(
            provider: .antigravity,
            projectPath: projectPath,
            toolKind: .execute,
            matchTitle: "Run swift test",
            decision: .allow
        )
        let denyRule = ACPPermissionRule(
            provider: .antigravity,
            projectPath: projectPath,
            toolKind: .execute,
            matchTitle: "Run swift test",
            decision: .deny
        )

        let policy = ACPPermissionPolicy(rules: [allowRule, denyRule])
        let decision = await policy.evaluate(
            provider: .antigravity,
            projectPath: projectPath,
            request: Self.makeRequest(kind: .execute, title: "Run swift test")
        )

        #expect(decision == "reject-once")
    }

    @Test("Rules never cross provider or project boundaries and blank project/title always prompt")
    func enforcesStrictScoping() async {
        let rule = ACPPermissionRule(
            provider: .antigravity,
            projectPath: "/tmp/workspace-a",
            toolKind: .edit,
            matchTitle: "Edit README.md",
            decision: .allow
        )
        let policy = ACPPermissionPolicy(rules: [rule])

        // Exact match allows.
        let matching = await policy.evaluate(
            provider: .antigravity,
            projectPath: "/tmp/workspace-a",
            request: Self.makeRequest(kind: .edit, title: "Edit README.md")
        )
        #expect(matching == "allow-once")

        // Different provider prompts.
        let wrongProvider = await policy.evaluate(
            provider: .claudeCode,
            projectPath: "/tmp/workspace-a",
            request: Self.makeRequest(kind: .edit, title: "Edit README.md")
        )
        #expect(wrongProvider == nil)

        // Different project prompts.
        let wrongProject = await policy.evaluate(
            provider: .antigravity,
            projectPath: "/tmp/workspace-b",
            request: Self.makeRequest(kind: .edit, title: "Edit README.md")
        )
        #expect(wrongProject == nil)

        // Nil or empty project always prompts.
        let nilProject = await policy.evaluate(
            provider: .antigravity,
            projectPath: nil,
            request: Self.makeRequest(kind: .edit, title: "Edit README.md")
        )
        #expect(nilProject == nil)

        let emptyTitle = await policy.evaluate(
            provider: .antigravity,
            projectPath: "/tmp/workspace-a",
            request: Self.makeRequest(kind: .edit, title: "   ")
        )
        #expect(emptyTitle == nil)
    }

    @Test("allowsSafeReads only bypasses prompting for read tool calls and never overrides deny")
    func safeReadsBehavior() async {
        let denyRead = ACPPermissionRule(
            provider: .antigravity,
            projectPath: "/tmp/workspace-a",
            toolKind: .read,
            matchTitle: "Read secrets.env",
            decision: .deny
        )
        let policy = ACPPermissionPolicy(rules: [denyRead], allowsSafeReads: false)

        // Opt-out by default prompts even for reads.
        let disabledRead = await policy.evaluate(
            provider: .antigravity,
            projectPath: "/tmp/workspace-a",
            request: Self.makeRequest(kind: .read, title: "Read Package.swift")
        )
        #expect(disabledRead == nil)

        await policy.setAllowsSafeReads(true)
        #expect(await policy.allowsSafeReadsDefault() == true)

        // Read without deny rule is auto-allowed with allowOnce.
        let allowedRead = await policy.evaluate(
            provider: .antigravity,
            projectPath: "/tmp/workspace-a",
            request: Self.makeRequest(kind: .read, title: "Read Package.swift")
        )
        #expect(allowedRead == "allow-once")

        // Explicit deny rule still wins over allowsSafeReads.
        let deniedRead = await policy.evaluate(
            provider: .antigravity,
            projectPath: "/tmp/workspace-a",
            request: Self.makeRequest(kind: .read, title: "Read secrets.env")
        )
        #expect(deniedRead == "reject-once")

        // Mutating and untyped calls still prompt when allowsSafeReads is enabled.
        for kind: ACPToolCallUpdate.Kind? in [.edit, .delete, .execute, .move, .fetch, .other, nil] {
            let decision = await policy.evaluate(
                provider: .antigravity,
                projectPath: "/tmp/workspace-a",
                request: Self.makeRequest(kind: kind, title: "Action")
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
        let policy = ACPPermissionPolicy(storageURL: fileURL)

        let ruleA = ACPPermissionRule(
            provider: .antigravity,
            projectPath: "/tmp/a",
            toolKind: .edit,
            matchTitle: "Edit A",
            decision: .allow
        )
        let ruleB = ACPPermissionRule(
            provider: .antigravity,
            projectPath: "/tmp/b",
            toolKind: .execute,
            matchTitle: "Run B",
            decision: .deny
        )
        await policy.recordRule(ruleA)
        await policy.recordRule(ruleB)

        let reloaded = ACPPermissionPolicy(storageURL: fileURL)
        await reloaded.load()
        let loadedRules = await reloaded.allRules()
        #expect(Set(loadedRules.map(\.id)) == [ruleA.id, ruleB.id])

        await reloaded.revokeAll(forProjectPath: "/tmp/a")
        let remaining = await reloaded.allRules()
        #expect(remaining.map(\.id) == [ruleB.id])
    }
}
