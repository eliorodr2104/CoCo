import Foundation
import Testing
@testable import CoCo

@Suite("Local session reader")
nonisolated struct LocalSessionReaderTests {

    private static func prompt(
        _ id      : String,
        session   : String = "s1",
        entrypoint: String = "cli",
        content   : String = "\"hello\"",
        extra     : String = ""
    ) -> String {
        """
        {"parentUuid":null,"isSidechain":false,\(extra)"type":"user","message":{"role":"user","content":\(content)},\
        "uuid":"\(id)","timestamp":"2026-12-20T12:00:00.000Z","entrypoint":"\(entrypoint)","sessionId":"\(session)"}
        """
    }

    private static func answer(_ model: String) -> String {
        """
        {"type":"assistant","message":{"model":"\(model)","content":[]},"uuid":"a","timestamp":"2026-12-20T12:00:01.000Z"}
        """
    }

    private static func codex(_ id: String, originator: String, source: String, turns: [String]) -> String {
        let meta = """
        {"timestamp":"2026-12-21T12:00:00.000Z","type":"session_meta","payload":{"id":"\(id)","originator":"\(originator)","source":\(source)}}
        """
        return ([meta] + turns.map {
            """
            {"timestamp":"2026-12-21T12:00:00.000Z","type":"turn_context","payload":{"turn_id":"\($0)","model":"gpt-5.4"}}
            """
        }).joined(separator: "\n")
    }

    /// Reads `files`, given by their path under a home folder of their own.
    private func read(
        _ files        : [String: String],
        excluding known: Set<String> = []
    ) async throws -> [String: Int] {
        let home = FileManager.default.temporaryDirectory.appending(path: "coco-sessions-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        for (path, text) in files {
            let file = home.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        let days  = try await LocalSessionReader(home: home).days(since: start, excluding: known)
        return Dictionary(days.map { ("\($0.provider)/\($0.model ?? "-")", $0.turns) }, uniquingKeysWith: +)
    }

    @Test("Counts what a person asked, once, with the model that answered")
    func countsPrompts() async throws {
        let lines = [
            Self.prompt("1"), Self.answer("claude-opus-5-5"),
            Self.prompt("2", content: #"[{"type":"tool_result","content":"x"}]"#),
            Self.prompt("3", extra: #""isMeta":true,"#),
            Self.prompt("4", extra: #""promptSource":"system","#),
            Self.prompt("5", content: #""<command-name>/clear</command-name>""#),
            Self.prompt("6"), Self.answer("<synthetic>"),
            Self.prompt("7"),
        ].joined(separator: "\n")
        let counts = try await read([
            ".claude/projects/p/s1.jsonl"            : lines,
            // A resumed session repeats what came before it.
            ".claude/projects/p/s2.jsonl"            : lines,
            ".claude/projects/p/s1/subagents/a.jsonl": Self.prompt("8"),
        ])
        #expect(counts == ["claudeCode/claude-opus-5-5": 1, "claudeCode/-": 2])
    }

    @Test("Never counts CoCo's own turns: headless sessions, or any it still knows by name")
    func leavesOutOwnTurns() async throws {
        let counts = try await read(
            [
                ".claude/projects/p/a.jsonl": Self.prompt("1", session: "mine", entrypoint: "sdk-cli"),
                ".claude/projects/p/b.jsonl": Self.prompt("2", session: "known"),
                ".claude/projects/p/c.jsonl": Self.prompt("3", session: "other"),
                ".codex/sessions/2026/12/21/a.jsonl": Self.codex("x", originator: "codex_exec", source: #""exec""#, turns: ["t1"]),
                ".codex/sessions/2026/12/21/e.jsonl": Self.codex("w", originator: "CoCo", source: #""vscode""#, turns: ["t6"]),
                ".codex/sessions/2026/12/21/b.jsonl": Self.codex("known", originator: "codex-tui", source: #""cli""#, turns: ["t2"]),
                ".codex/sessions/2026/12/21/c.jsonl": Self.codex("y", originator: "codex-tui", source: #"{"subagent":{}}"#, turns: ["t3"]),
                ".codex/sessions/2026/12/21/d.jsonl": Self.codex("z", originator: "codex-tui", source: #""cli""#, turns: ["t4", "t4", "t5"]),
            ],
            excluding: ["known"]
        )
        #expect(counts == ["claudeCode/-": 1, "codex/gpt-5.4": 2])
    }

    @Test("Nothing to read is no error")
    func readsNothing() async throws {
        #expect(try await read([:]).isEmpty)
    }

    @Test("Importing again replaces, and what CoCo counted is cleared apart")
    func keepsImportedApart() async throws {
        let own      = UsageLedger(fileURL: nil)
        let imported = UsageLedger(fileURL: nil)
        var day      = UsageDay(day: "2026-12-20", provider: .codex, model: nil)
        day.turns = 3
        try await own.record(provider: .codex, model: nil, seconds: 1, failed: false, usage: nil)
        try await imported.replace(with: [day])
        try await imported.replace(with: [day])
        #expect(await imported.days().map(\.turns) == [3])
        try await imported.clear()
        #expect(await imported.days().isEmpty)
        #expect(await own.days().count == 1)
    }
}
