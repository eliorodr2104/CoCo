import Foundation
import Testing
@testable import CoCo

struct AgentNoticeTests {

    @Test("No secret gets into a notice, whatever it looks like", arguments: [
        ("401 for Authorization: Bearer abc.def-123", "abc.def"),
        ("API_KEY=canary1 was refused", "canary1"),
        (#"{"access_token": "canary 2", "ok": 1}"#, "canary 2"),
        ("spawn mcp --api-key canary3 failed", "canary3"),
        ("GET https://user:canary4@host.dev/mcp", "canary4"),
        ("GET https://host.dev/mcp?sig=canary5&x=1 failed", "canary5"),
        ("bad key sk-ant-canary6xyz", "canary6"),
        ("bad ghp_canary7canary7", "canary7"),
        ("jwt eyJhbGciOi.canary8.sig", "canary8"),
        ("got 0123456789abcdef0123456789abcdef", "abcdef"),
        ("password: 'my canary9'", "canary9"),
        ("the server said open-sesame", "sesame"),
    ])
    func hidesSecrets(words: String, secret: String) {
        let notice = AgentNotice.serverFailed("db", reason: words, hiding: ["open-sesame"])
        #expect(!notice.text.contains(secret))
        #expect(notice.text.hasPrefix("MCP server “db” is not available: ") && notice.text.contains(SecretRedaction.mark))
        #expect(!AgentNotice.retrying(words + " open-sesame").text.contains(secret) || secret == "sesame")
    }

    @Test("Words that are no secret stay", arguments: [
        "spawn /usr/local/bin/npm-mcp-server ENOENT", "connection refused by 127.0.0.1:8317", "stream disconnected before completion, retrying 2/5 in 200ms",
        "please re-authenticate now", "skeleton-loader-missing",
    ])
    func keepsWords(words: String) {
        #expect(SecretRedaction.line(words) == words)
    }

    @Test("A notice is one short line, and a secret at the end of what is read is not shown in half")
    func isShort() {
        let line = SecretRedaction.line("a\n  b\u{1B}[31mc" + String(repeating: " word", count: 100_000))
        #expect(line.hasPrefix("a bc word") && line.count == SecretRedaction.shownLength + 1)
        let long = String(repeating: "api_key=0123456789 ", count: 52) + "token=" + String(repeating: "z", count: 9_000)
        #expect(!SecretRedaction.line(long).contains("z"))
    }

    @Test("A plan keeps the state of each step, in either agent's words, through the chat's file")
    func plans() throws {
        let steps = try ["in_progress", "inProgress", "completed", "pending", "new"].map { state in
            try #require(PlanStep(json: .object(["content": .string("[x] do\nit"), "status": .string(state)])))
        }
        #expect(steps.map(\.state) == [.inProgress, .inProgress, .completed, .pending, .pending])
        #expect(PlanStep.read(PlanStep.written(steps)) == steps && steps[0].text == "[x] do it")
        #expect(PlanStep(json: .object(["content": .string(" ")])) == nil)
        #expect(PlanStep.read(PlanStep.written(Array(repeating: PlanStep(String(repeating: "x", count: 9_000)), count: 500))).count == PlanStep.limit.steps)
    }

    @Test("Of what a command prints without end only the last lines are held")
    func liveOutput() {
        var output = LiveOutput()
        for number in 0..<50_000 { output.append("line \(number)\n") }
        #expect(output.tail.utf8.count <= LiveOutput.limit)
        #expect(output.tail.hasPrefix("line ") && output.tail.hasSuffix("line 49999\n"))
        #expect(LiveOutput.tail(of: "10%\r20%\r\n\u{1B}[32mok\u{1B}[0m\n30%\r") == "20%\nok\n30%")
        #expect(LiveOutput.tail(of: String(repeating: "é", count: 9_000)).utf8.count <= LiveOutput.limit + 3)
    }
}
