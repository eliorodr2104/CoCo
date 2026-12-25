import Foundation
import Testing
@testable import CoCo

struct ToolDiffTests {

    private func json(_ text: String) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    private func words(_ patch: String?) throws -> [String] {
        try #require(patch.flatMap(ToolDiff.init)).lines.map { line in
            switch line.kind {
            case .file:     "file \(line.text)"
            case .gap:      "gap"
            case .context:  " \(line.text)"
            case .addition: "+\(line.text)"
            case .deletion: "-\(line.text)"
            }
        }
    }

    private func change(from old: String?, to new: String, in path: String = "/a.txt") -> JSONValue {
        .object(["type": .string("diff"), "path": .string(path), "oldText": old.map(JSONValue.string) ?? .null, "newText": .string(new)])
    }

    @Test("Claude's patch and its new files are read, and a result without either is no edit")
    func claude() throws {
        let edit = try json(#"{"filePath":"/a b.txt","structuredPatch":[{"oldStart":1,"oldLines":2,"newStart":1,"newLines":2,"lines":[" one","--- two","+TWO"]},{"oldStart":9,"oldLines":1,"newStart":9,"newLines":0,"lines":["-x","\\ No newline at end of file"]}]}"#)
        #expect(try words(ToolDiff.patch(claudeResult: edit)) == ["file /a b.txt", " one", "--- two", "+TWO", "gap", "-x"])
        let write = try json(#"{"type":"create","filePath":"/new","content":"one\r\n\ntwo\n","structuredPatch":[],"originalFile":null}"#)
        #expect(try words(ToolDiff.patch(claudeResult: write)) == ["file /new", "+one", "+", "+two"])
        for other in [#"{"type":"update","filePath":"/a","content":"x","structuredPatch":[]}"#, #"{"stdout":"x"}"#, #""Error""#] {
            #expect(ToolDiff.patch(claudeResult: try json(other)) == nil)
        }
        #expect(ToolDiff.patch(claudeResult: nil) == nil)
    }

    @Test("Codex tells a patch of what changed, and the content of what is new or gone")
    func codex() throws {
        let changes = try json(#"[{"path":"a","kind":{"type":"update"},"diff":"--- a\n+++ a\n@@ -1 +1 @@ func x()\n-1\n+2\n\n\nMoved to: b"},{"path":"n","kind":{"type":"add"},"diff":"+new\n"},{"path":"g","kind":{"type":"delete"},"diff":"gone"}]"#)
        #expect(try words(ToolDiff.patch(codexChanges: changes.arrayValue ?? [])) == ["file a", "-1", "+2", "file n", "++new", "file g", "-gone"])
    }

    @Test("Of the two texts ACP tells only what differs is kept, with a few lines around it")
    func acp() throws {
        let old = (1...30).map { "line \($0)" }
        var new = old
        new[4]  = "five"
        new.insert("more", at: 20)
        let patch = ToolDiff.patch(acpContent: .array([change(from: old.joined(separator: "\n"), to: new.joined(separator: "\n")), change(from: nil, to: "x", in: "/b")]))
        #expect(try words(patch) == [
            "file /a.txt", " line 2", " line 3", " line 4", "-line 5", "+five", " line 6", " line 7", " line 8",
            "gap", " line 18", " line 19", " line 20", "+more", " line 21", " line 22", " line 23", "file /b", "+x",
        ])
        #expect(patch?.contains("@@ -2,7 +2,7 @@\n") == true && patch?.contains("@@ -18,6 +18,7 @@\n") == true)
        #expect(ToolDiff.patch(acpContent: .array([change(from: "same\n", to: "same\n")])) == nil)
        #expect(ToolDiff.patch(acpContent: .array([.object(["type": .string("content")])])) == nil)

        let call = try #require(ProviderToolCallUpdate(json: .object(["toolCallId": .string("1"), "content": .array([change(from: "a", to: "b")])])))
        // An end that says nothing of it does not lose it.
        #expect(ProviderToolCallUpdate(toolCallID: "1", status: .completed).merged(into: call).diff == call.diff && call.diff != nil)
    }

    @Test("A giant edit is cut to what is kept, and still counted whole", .timeLimit(.minutes(1)))
    func cuts() throws {
        let old   = (0..<100_000).map { "old \($0)" }.joined(separator: "\n")
        let new   = (0..<150_000).map { "new \($0)" }.joined(separator: "\n")
        let patch = try #require(ToolDiff.patch(acpContent: .array([change(from: old, to: new)])))
        let diff  = try #require(ToolDiff(patch))
        #expect(patch.utf8.count < ToolDiff.keptBytes + 100)
        #expect(diff.added == 150_000 && diff.removed == 100_000)
        #expect(diff.lines.count { $0.kind != .file } + diff.leftOut == 250_000)

        // A minified file is one line.
        let wide = try #require(ToolDiff.patch(acpContent: .array([change(from: nil, to: String(repeating: "x", count: 5_000_000))])))
        #expect(wide.utf8.count < 1_000 && ToolDiff(wide)?.added == 1)

        let blocks = RowPreparation.diffBlocks(diff, index: 0)
        #expect(blocks[0].string == "Changes   +150000   −100000")
        #expect(blocks[1].string.split(separator: "\n").count == ToolDiff.shownLines + 1)
        #expect(blocks[1].string.hasSuffix("… \(250_000 - ToolDiff.shownLines) more lines"))
    }

    @Test("A step shows the edit, and neither a command's output nor an older chat's edit passes for one")
    func steps() throws {
        func step(_ summary: String, _ detail: String?, _ type: ConversationEventType = .toolCompleted) -> ToolStep {
            ToolStep(ConversationEvent(conversationID: UUID(), type: type, summary: summary, detail: detail))
        }
        let patch = ToolDiff.patch(acpContent: .array([change(from: "a", to: "b")]))
        #expect(step("Edited a.txt", patch).diff?.added == 1)
        #expect(step("Ran git diff", patch).diff == nil)
        #expect(step("Error: Edited a.txt", patch, .toolFailed).diff == nil)
        #expect(step("Edited a.txt", nil).diff == nil && !step("Edited a.txt", nil).hasBox)

        let line = RowPreparation.toolLine([step("Edited a.txt", patch)], isExpanded: true, ending: .completed)
        #expect(line.blocks.map(\.string) == ["Edited a.txt   +1   −1", "Changes   +1   −1", "− a\n+ b"])
    }
}
