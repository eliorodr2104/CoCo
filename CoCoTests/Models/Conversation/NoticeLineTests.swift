import Foundation
import Testing
@testable import CoCo

struct NoticeLineTests {

    @Test("Notices are short, and one kept from before is read into the same words", arguments: [
        (AgentNotice.retrying("the model is overloaded", attempt: 2, of: 10).text, "Retrying 2/10 · Overloaded", NoticeLine.Subject.retry),
        ("Trying again (2 of 10): the service is overloaded (529)", "Retrying 2/10 · Overloaded", .retry),
        ("Trying again: Reconnecting... 1/5", "Retrying 1/5 · Reconnecting", .retry),
        (AgentNotice.retrying("Reconnecting... 1/5").text, "Retrying 1/5 · Reconnecting", .retry),
        ("MCP server “docs” is not available: HTTP 401 [hidden]", "MCP “docs” unavailable · HTTP 401 [hidden]", .server),
        ("MCP server “docs” is not available", "MCP “docs” unavailable", .server),
        (AgentNotice.serverFailed("docs", reason: "spawn /bin/x ENOENT", hiding: []).text, "MCP “docs” unavailable · Spawn /bin/x ENOENT", .server),
        ("Plan limit reached, until Dec 25, 2026 at 3:27 PM", "Plan limit · Resets Dec 25, 2026 at 3:27 PM", .limit),
        (AgentNotice.limitReached(resetsAt: nil).text, "Plan limit reached", .limit),
        ("Something else", "Something else", .other),
    ])
    func words(saved: String, shown: String, subject: NoticeLine.Subject) {
        let line = NoticeLine(saved)
        #expect(line.text == shown && line.subject == subject)
        // Reading what is short already changes nothing.
        #expect(NoticeLine(shown).text == shown)
    }

    @Test("A limit that ends today says the time, and one that ends another day the day too")
    func limits() {
        let noon = Calendar.current.startOfDay(for: .now).addingTimeInterval(12 * 3_600)
        let time = noon.addingTimeInterval(3_600)
        #expect(AgentNotice.limitReached(resetsAt: time, now: noon).text == "Plan limit · Resets \(time.formatted(date: .omitted, time: .shortened))")
        let later = noon.addingTimeInterval(3 * 86_400)
        #expect(AgentNotice.limitReached(resetsAt: later, now: noon).text == "Plan limit · Resets \(later.formatted(date: .abbreviated, time: .shortened))")
    }

    @Test("A secret at the start of a reason stays hidden, though its first letter may change", arguments: ["open-sesame", "sk-ant-canary6xyz1234", "ghp_canary7canary7"])
    func hidesFirst(secret: String) {
        for text in [
            AgentNotice.serverFailed("db", reason: "\(secret) refused", hiding: ["open-sesame"]).text,
            AgentNotice.serverFailed("db", reason: "the server is \(secret) (401)", hiding: ["open-sesame"]).text,
        ] {
            #expect(text.contains(SecretRedaction.mark) && !text.lowercased().contains(secret.dropFirst(3)))
        }
    }

    @Test("A change of model names both as people do, and tells whose they are")
    func models() {
        let line = NoticeLine(AgentNotice.modelChanged(from: "claude-opus-5-5", to: "claude-sonnet-5-5").text)
        #expect(line.subject == .model(from: "claude-opus-5-5", to: "claude-sonnet-5-5"))
        #expect(line.text == "Opus 5.5 → Sonnet 5.5" && line.spoken == "Model changed from Opus 5.5 to Sonnet 5.5")

        let names = [
            "gpt-6-luna": "GPT-6 Luna", "gpt-5.4-mini": "GPT-5.4 Mini", "claude-haiku-4-5-20251001": "Haiku 4.5",
            "anthropic/claude-opus-5-5": "Opus 5.5", "claude-opus-5-5[1m]": "Opus 5.5 1M", "some/other": "some/other",
        ]
        for (id, name) in names { #expect(ModelInfo.displayName(for: id) == name) }
        #expect(["claude-opus-5-5", "openai/gpt-6-luna", "gemini-3-pro", "house-model"].map(ModelInfo.maker) == [.claudeCode, .codex, .gemini, nil])
    }
}
