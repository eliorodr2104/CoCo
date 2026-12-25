#if os(macOS)
import Testing
@testable import CoCo

@Suite("Permission and diagnostic words")
struct PermissionSummaryTests {

    private func rule(
        _ title  : String,
        kind     : ProviderToolCallUpdate.Kind,
        targets  : [String],
        decision : ProviderPermissionRule.Decision = .allow
    ) -> ProviderPermissionRule {
        ProviderPermissionRule(
            provider   : .codex,
            projectPath: "/Users/me/Projects/Docs",
            toolKind   : kind,
            matchTitle : title,
            targets    : targets,
            decision   : decision
        )
    }

    @Test("A rule is told from its project, and in full where there is room")
    func rules() {
        let command = rule("`swift build`", kind: .execute, targets: ["$ swift build -c release", "in /Users/me/Projects/Docs"])
        #expect(command.actionTitle == "Run swift build")
        #expect(command.projectName == "Docs")
        #expect(command.shortTarget == "swift build -c release")
        #expect(command.stateTitle == "Allowed")
        #expect(command.fullText.contains("/Users/me/Projects/Docs"))

        let elsewhere = rule("Edit a file", kind: .edit, targets: ["/Users/me/Projects/Docs/a/b.md", "/etc/hosts"], decision: .deny)
        #expect(elsewhere.actionTitle == "Edit a file")
        // What is outside the project keeps its whole path.
        #expect(elsewhere.shortTarget == "a/b.md, /etc/hosts")
        #expect(elsewhere.stateTitle == "Denied")
    }

    @Test("An older rule with no target does not say it allows what it no longer does")
    func older() {
        #expect(rule("Edit", kind: .edit, targets: []).stateTitle == "Asks again")
        #expect(rule("Edit", kind: .edit, targets: [], decision: .deny).stateTitle == "Denied")
        #expect(rule("Edit", kind: .edit, targets: [], decision: .deny).shortTarget == "Any target")
    }

    @Test("Events are in words, with none of the protocol's own", arguments: [
        ("session/request_permission", "asked", "Permission request", "Asked user"),
        ("session/request_permission", "refused: no running turn owns the session", "Permission request", "Refused"),
        ("session/new", "invalid_response", "New session", "Unexpected reply"),
        ("initialize", "ok", "Connection", "OK"),
        ("unreadable line (482 bytes)", "skipped", "Unreadable reply", "Skipped"),
        ("session/set_mode", "sent", "Set mode", "Sent"),
    ])
    func events(kind: String, outcome: String, title: String, outcomeTitle: String) {
        let event = ProviderDiagnosticEvent(provider: .codex, phase: .request, direction: .outgoing, kind: kind, outcome: outcome)
        #expect(event.title == title)
        #expect(event.outcomeTitle == outcomeTitle)
    }

    @Test("Durations are short", arguments: [(nil, "—"), (0.4, "0 ms"), (214, "214 ms"), (1840, "1.8 s")] as [(Double?, String)])
    func durations(milliseconds: Double?, expected: String) {
        let event = ProviderDiagnosticEvent(
            provider: .codex, phase: .request, direction: .outgoing, kind: "x", durationMs: milliseconds, outcome: "ok"
        )
        #expect(event.durationTitle == expected)
    }
}
#endif
