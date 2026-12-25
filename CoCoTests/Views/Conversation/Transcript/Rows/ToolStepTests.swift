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

    @Test("A folded line of several steps says how many lines they changed")
    func summaryCounts() {
        func edit(_ file: String, _ lines: String) -> ConversationEvent {
            event(.toolCompleted, "Edited \(file)", detail: "diff --git a/\(file) b/\(file)\n--- a/\(file)\n+++ b/\(file)\n@@ -1 +1 @@\n\(lines)")
        }
        let read = event(.toolCompleted, "Read a.swift")
        func line(_ events: ConversationEvent...) -> String {
            RowPreparation.toolLine(events.map(ToolStep.init), isExpanded: false, ending: .completed).blocks[0].string
        }
        #expect(line(read, edit("a.swift", "-old\n+new\n+more")) == "Changed 1 file   +2   −1")
        #expect(line(edit("a.swift", "+one"), edit("b.swift", "+two")) == "Changed 2 files   +2")
        #expect(line(read, event(.toolCompleted, "Edited a.swift")) == "Changed 1 file")
    }

    @Test("A failure says its exit code, why, and what to ask, and nothing it does not know")
    func failure() throws {
        let step = ToolStep(event(.toolFailed, "Error: Ran git push", detail: "Exit code 1\nTo x\nerror: failed to push"))
        #expect(step.exitCode == 1 && step.output == "To x\nerror: failed to push")
        #expect(step.failure?.reason == "error: failed to push")
        #expect(step.failure?.headline(over: step.shownOutput) == "Exit code 1")
        #expect(step.failure?.headline(over: nil) == "Exit code 1 · error: failed to push")

        let silent = ToolStep(event(.toolFailed, "Error: Edited a.swift"))
        #expect(silent.failureText == nil && silent.failure?.headline(over: nil) == nil)
        #expect(RowAction.failureActions(of: silent, at: 0) == [.askToFix(step: 0)])
        #expect(!ToolFailure.isError("Executed 12 tests, with 0 failures"))
    }

    @Test("What a command printed is read line by line, with what sums it up apart")
    func outcome() {
        let tests = ToolOutcome((1...14).map { "✔ Test \($0) passed" }.joined(separator: "\n") + "\n✔ Test run with 14 tests passed", isFailure: false)
        #expect(tests.passed == 14 && tests.failed == 0 && tests.hidden == 2)
        #expect(tests.summary == "Test run with 14 tests passed")
        #expect(tests.lines.first == .init(mark: .passed, text: "Test 3 passed"))

        let failure = ToolOutcome("To x\nerror: no\n2 files", isFailure: true)
        #expect(failure.lines.map(\.mark) == [.plain, .failed, .plain] && failure.summary == nil)
        #expect(ToolOutcome("Build complete!", isFailure: false).summary == nil)
    }

    @Test("Only the last step that moved commits is drawn with them, and each log with its own")
    func histories() {
        let steps = [
            ToolStep(event(.toolCompleted, "Ran git log --oneline -1", detail: "3bf9642 One")),
            ToolStep(event(.toolCompleted, "Ran git commit -m x", detail: "[main 7d20c4e] x")),
            ToolStep(event(.toolCompleted, "Ran git push")),
            ToolStep(event(.toolCompleted, "Ran git checkout -- a.swift")),
            ToolStep(event(.toolFailed, "Error: Ran git push")),
        ]
        let found = ToolStep.histories(in: steps)
        #expect(found.map(\.index) == [0, 2])
        #expect(found.map(\.history) == [.listed(["3bf9642"]), .latest])
    }
}
