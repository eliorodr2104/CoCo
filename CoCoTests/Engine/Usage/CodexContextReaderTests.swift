#if os(macOS)
import Foundation
import Testing
@testable import CoCo

struct CodexContextReaderTests {

    private let thread = "01a2b3c4-0000-7000-8000-00000000abcd"
    private let day    = Date(timeIntervalSince1970: 1_780_000_000)

    private func count(_ tokens: Int, window: String = "258400") -> String {
        #"{"timestamp":"t","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":999999},"last_token_usage":{"total_tokens":\#(tokens)},"model_context_window":\#(window)},"rate_limits":null}}"# + "\n"
    }

    private func append(_ text: String, to file: URL) throws {
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
        try handle.close()
    }

    @Test("Reads the last count of its own thread only, then only what is new, and tells a compaction")
    func reads() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "coco-codex-context-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let parts  = Calendar.current.dateComponents([.year, .month, .day], from: day)
        let folder = root.appending(path: String(format: "%04d/%02d/%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "rollout-2026-05-28T10-00-00-\(thread).jsonl")
        try Data((#"{"type":"session_meta","payload":{}}"# + "\n" + count(1_000) + count(48_200)).utf8).write(to: file)
        try Data(count(7).utf8).write(to: folder.appending(path: "rollout-x-other.jsonl"))

        let reader = CodexContextReader(root: root)
        #expect(await reader.context(of: thread, now: day) == TurnUsage(contextTokens: 48_200, contextWindow: 258_400))
        #expect(await reader.context(of: thread, now: day) == nil)

        // A line still being written waits for its end.
        let next = count(60_000, window: "null")
        try append(#"{"type":"compacted","payload":{}}"# + "\n" + next.prefix(40), to: file)
        #expect(await reader.context(of: thread, now: day) == nil)
        try append(String(next.dropFirst(40)) + #"{"type":"event_msg","payload":{"type":"token_count","info":null}}"# + "\n", to: file)
        let usage = await reader.context(of: thread, now: day)
        #expect(usage?.contextTokens == 60_000 && usage?.contextWindow == nil)
        // The compaction was read before there was a count to tell it with, and is told once.
        #expect(usage?.wasCompacted == true)
        try append(count(61_000), to: file)
        #expect(await reader.context(of: thread, now: day)?.wasCompacted == false)

        // A thread that goes on days later is still found.
        let later = Calendar.current.date(byAdding: .day, value: 40, to: day) ?? day
        let old   = CodexContextReader(root: root)
        #expect(await old.context(of: thread, now: later)?.contextTokens == 61_000)
        try append(count(62_000), to: file)
        #expect(await old.context(of: thread, now: later)?.contextTokens == 62_000)

        // One that is nowhere is looked for everywhere once, and still where a new one would be.
        let new  = UUID().uuidString.lowercased()
        #expect(await old.context(of: new, now: day) == nil)
        try Data(count(5).utf8).write(to: folder.appending(path: "rollout-y-\(new).jsonl"))
        #expect(await old.context(of: new, now: later) == nil)
        #expect(await old.context(of: new, now: day)?.contextTokens == 5)

        #expect(await reader.context(of: "../\(thread)", now: day) == nil)
        #expect(await CodexContextReader(root: root).context(of: UUID().uuidString, now: day) == nil)
    }
}
#endif
