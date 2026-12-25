import Foundation
import Testing
@testable import CoCo

extension ACPClientTests {

    @Test("A turn's plan, edits, output and cost are told, and a model the agent changed by itself")
    func tellsRicherTurns() async throws {
        let transport = ScriptedACPTransport { message, transport in
            guard let id = message["id"], let method = message["method"]?.stringValue, method != "session/prompt" else { return }
            let result = method == "session/new" ? #"{"sessionId":"s","models":{"currentModelId":"big","availableModels":[{"modelId":"big"},{"modelId":"small"}]}}"# : #"{"protocolVersion":1}"#
            await transport.emitRaw(Data(#"{"jsonrpc":"2.0","id":\#(id.intValue ?? 0),"result":\#(result)}"#.utf8))
        }
        let client = ACPClient(provider: .antigravity, transport: transport)
        try await client.connect()
        _ = try await client.newSession(cwd: "/tmp", mcpServers: [])
        let turn = Task { try await client.prompt(sessionID: "s", blocks: [.text("go")]) }
        await transport.waitForSentCount(3)
        for update in [
            #"{"sessionUpdate":"plan","entries":[{"content":"Look","priority":"high","status":"completed"},{"content":"Fix","priority":"low","status":"in_progress"}]}"#,
            #"{"sessionUpdate":"tool_call_update","toolCallId":"e","status":"completed","content":[{"type":"diff","path":"/a","oldText":"1\n","newText":"2\n"}]}"#,
            #"{"sessionUpdate":"tool_call_update","toolCallId":"c","status":"in_progress","content":[{"type":"content","content":{"type":"text","text":"so far"}}]}"#,
            #"{"sessionUpdate":"usage_update","used":5,"size":10,"cost":{"amount":0.5,"currency":"USD"}}"#,
            #"{"sessionUpdate":"usage_update","used":6,"size":10}"#,
            #"{"sessionUpdate":"current_model_update","currentModelId":"small"}"#,
        ] {
            await transport.emitRaw(Data(#"{"jsonrpc":"2.0","method":"session/update","params":{"sessionId":"s","update":\#(update)}}"#.utf8))
        }
        var told: [ProviderSessionUpdate] = []
        for await update in await client.updates {
            if case .connectionStateChanged = update { continue }
            told.append(update)
            if case .notice = update { break }
        }
        #expect(told.first == .plan(sessionID: "s", entries: [PlanStep("Look", .completed), PlanStep("Fix", .inProgress)]))
        let calls = told.compactMap { if case .toolCallUpdate(_, let call) = $0 { call } else { nil } }
        #expect(calls.first?.diff.flatMap(ToolDiff.init)?.added == 1 && calls.last?.output == "so far")
        #expect(told.contains(.costUpdated(sessionID: "s", try #require(AgentCost(amount: 0.5, currency: "USD")))))
        #expect(told.last == .notice(sessionID: "s", .modelChanged(from: "big", to: "small")))
        // One without a cost does not take it back.
        #expect(await client.lastTurnUsage(for: "s")?.cost?.amount == 0.5)
        await client.disconnect()
        _ = await turn.result
    }
}
