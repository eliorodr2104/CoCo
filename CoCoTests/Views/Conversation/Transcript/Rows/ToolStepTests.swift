import Foundation
import Testing
@testable import CoCo

struct ToolStepTests {

    private func event(
        _ type  : ConversationEventType,
        _ text  : String,
        at time : TimeInterval = 0,
        detail  : String? = nil
    ) -> ConversationEvent {
        ConversationEvent(
            conversationID: UUID(),
            timestamp     : Date(timeIntervalSince1970: time),
            type          : type,
            summary       : text,
            detail        : detail
        )
    }

    private func steps(_ events: ConversationEvent...) -> [ToolStep] {
        var steps: [ToolStep] = []
        for event in events {
            ToolStep.record(event, in: &steps)
        }
        return steps
    }

    @Test("The end of a call completes the step its start began")
    func merging() {
        let steps = steps(
            event(.toolStarted, "Ran swift build…", at: 10),
            event(.toolStarted, "Ran swift build…", at: 11),
            event(.toolCompleted, "Ran swift build", at: 14, detail: "Build complete!")
        )
        #expect(steps.count == 1)
        #expect(steps.first?.state == .completed)
        #expect(steps.first?.duration == 4)
        #expect(steps.first?.output == "Build complete!")
        #expect(steps.first?.line == "Ran swift build")
    }

    @Test("A failure keeps what was being done, and a later call of the same is a step of its own")
    func failing() {
        let steps = steps(
            event(.toolStarted, "Read a.swift…"),
            event(.toolFailed, "Error: a.swift"),
            event(.toolStarted, "Read a.swift…")
        )
        #expect(steps.map(\.state) == [.failed, .running])
        #expect(steps.first?.kind == .read)
        #expect(steps.first?.label == "Read failed")
    }

    @Test("Kinds and names are read from what agents write", arguments: [
        ("Edited App/Views/Row.swift", .edit, "Row.swift", "App/Views"),
        ("Created /a/b/c/d/e/New.swift", .edit, "New.swift", "…/d/e"),
        ("Edited a/One.swift, b/Two.swift", .edit, "One.swift, Two.swift", nil),
        ("git status", .command, "git status", nil),
        ("mcp__github__create_issue", .tool, "create_issue", "github"),
        ("WebSearch", .web, "WebSearch", nil),
        ("Read", .tool, "Read", nil),
    ] as [(String, ToolStep.Kind, String, String?)])
    func parsing(text: String, kind: ToolStep.Kind, name: String, place: String?) {
        let step = ToolStep(event(.toolCompleted, text))
        #expect(step.kind == kind)
        #expect(step.name == name)
        #expect(step.place == place)
    }

    @Test("A thought is never left running")
    func thought() {
        let step = ToolStep(event(.toolStarted, "Thought: Start small…"))
        #expect(step.kind == .thought && step.state == .completed && step.target == "Start small")
    }

    @Test("Long output keeps its end and says how much is missing")
    func output() {
        let text  = (1...30).map { "line \($0)" }.joined(separator: "\n")
        let shown = ToolStep(event(.toolCompleted, "Ran x", detail: text)).shownOutput ?? ""
        #expect(shown.hasPrefix("… 18 earlier lines\nline 19\n"))
        #expect(shown.hasSuffix("line 30"))
        #expect(ToolStep(event(.toolCompleted, "Ran x", detail: "one\ntwo\n")).shownOutput == "one\ntwo")
        // Its Copy button gives all of it.
        #expect(ToolStep(event(.toolCompleted, "Ran x", detail: text)).boxText.contains("line 1\nline 2\n"))
    }

    @Test("A finished line counts files once and says what failed")
    func summary() {
        let steps = steps(
            event(.toolCompleted, "Edited a.swift"),
            event(.toolCompleted, "Edited a.swift"),
            event(.toolFailed, "Error: Ran swift test")
        )
        #expect(TranscriptWording.toolSummary(steps, ending: .completed) == "Changed 1 file and ran 1 command · 1 failed")
        #expect(TranscriptWording.toolSummary([], ending: .stopped) == "Completed · stopped")
    }
}
