import Foundation
import Testing
@testable import CoCo

/// A session that is picked up again, and words that join a turn under way.
extension ACPClientTests {

    /// Connects to an agent with `capabilities` that has the session `old`. Prompts wait for the test.
    private func open(
        _ capabilities   : String,
        steersByPrompting: Bool = false,
        steering outcome : String = "injected"
    ) async throws -> (client: any ProviderClientProtocol, transport: ScriptedACPTransport) {
        let transport = ScriptedACPTransport { message, transport in
            guard let id = message["id"]?.intValue, let method = message["method"]?.stringValue, method != "session/prompt" else { return }
            let known  = message["params"]?["sessionId"]?.stringValue == "old"
            let answer = switch method {
            case "initialize":                           #""result":{"protocolVersion":1,"agentCapabilities":\#(capabilities),"_meta":{"steering":{"supported":true}}}"#
            case "session/new":                          #""result":{"sessionId":"new"}"#
            case "session/fork" where known:             #""result":{"sessionId":"branch"}"#
            case "session/resume", "session/load":       known ? #""result":{}"# : #""error":{"code":-32602,"message":"No such session"}"#
            case "_session/steering":                    #""result":{"outcome":"\#(outcome)"}"#
            default:                                     #""result":{}"#
            }
            if ["session/load", "session/fork"].contains(method), known {
                await transport.emitRaw(Data(#"{"method":"session/update","params":{"sessionId":"old","update":{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"told again"}}}}"#.utf8))
            }
            await transport.emitRaw(Data(#"{"jsonrpc":"2.0","id":\#(id),\#(answer)}"#.utf8))
        }
        // Through the protocol, whose defaults would hide a method that does not fit it.
        let client: any ProviderClientProtocol = ACPClient(provider: .antigravity, transport: transport, steersByPrompting: steersByPrompting)
        try await client.connect()
        return (client, transport)
    }

    /// The ID of the prompt that says `text`, once it was sent.
    private func prompt(_ text: String, on transport: ScriptedACPTransport) async -> Int? {
        let limit = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < limit {
            let sent = await transport.sentMessages().first {
                $0["method"]?.stringValue == "session/prompt" && $0["params"]?["prompt"]?.arrayValue?.first?["text"]?.stringValue == text
            }
            if let id = sent?["id"]?.intValue { return id }
            await Task.yield()
        }
        return nil
    }

    private func words(_ update: ProviderSessionUpdate) -> String {
        switch update {
        case .agentMessageChunk(_, let text): text
        case .agentMessageEnded:              "|"
        case .turnCompleted(_, let reason):   "<\(reason)>"
        default:                              ""
        }
    }

    @Test("A session is picked up the way the agent can, and what it cannot pick up begins anew", arguments: [
        (#"{"loadSession":true,"sessionCapabilities":{"resume":{},"fork":{}}}"#, SessionOrigin.resume("old"), "session/resume", OpenedSession(id: "old", remembers: true)),
        (#"{"loadSession":true}"#, .resume("old"), "session/load", OpenedSession(id: "old", remembers: true)),
        (#"{"loadSession":true}"#, .resume("lost"), "session/new", OpenedSession(id: "new", remembers: false)),
        (#"{}"#, .resume("old"), "session/new", OpenedSession(id: "new", remembers: false)),
        (#"{"sessionCapabilities":{"fork":{}}}"#, .fork("old"), "session/fork", OpenedSession(id: "branch", remembers: true)),
        (#"{"loadSession":true}"#, .fork("old"), "session/new", OpenedSession(id: "new", remembers: false)),
        (#"{"loadSession":true}"#, .new, "session/new", OpenedSession(id: "new", remembers: false)),
    ])
    func picksUp(capabilities: String, origin: SessionOrigin, method: String, opened: OpenedSession) async throws {
        let (client, transport) = try await open(capabilities)
        let heard = Task { await client.updates.reduce(into: "") { $0 += words($1) } }
        #expect(try await client.openSession(cwd: "/tmp", mcpServers: [], from: origin) == opened)
        #expect(await transport.sentMessages().last?["method"]?.stringValue == method)
        #expect(await client.remoteSessionID(for: opened.id) == opened.id)
        await client.disconnect()
        // The chat shows its past already, while the one a fork leaves behind may be in the middle of a turn.
        #expect(await heard.value == (method == "session/fork" ? "told again" : ""))
    }

    @Test("More words go into the turn under way, unless the agent does not take them or there is none", arguments: ["injected", "promptRequired"])
    func steers(outcome: String) async throws {
        let (client, transport) = try await open("{}", steering: outcome)
        _ = try await client.newSession(cwd: "/tmp", mcpServers: [])
        #expect(await client.steer(sessionID: "new", blocks: [.text("early")]) == false)
        #expect(await transport.sentMessages().contains { $0["method"]?.stringValue == "_session/steering" } == false)

        let turn = Task { try await client.prompt(sessionID: "new", blocks: [.text("one")]) }
        let id   = try #require(await prompt("one", on: transport))
        #expect(await client.steer(sessionID: "new", blocks: [.text("two")]) == (outcome == "injected"))
        await transport.emitRaw(Data(#"{"id":\#(id),"result":{"stopReason":"end_turn","usage":{"inputTokens":7,"cachedReadTokens":3,"cachedWriteTokens":1,"outputTokens":2}}}"#.utf8))
        #expect(try await turn.value == "end_turn")
        let usage = await client.lastTurnUsage(for: "new")
        #expect([usage?.inputTokens, usage?.cachedTokens, usage?.outputTokens] == [8, 3, 2])
    }

    @Test("An agent that is steered by a second prompt ends the turn with the last answer, and may refuse it", arguments: [true, false])
    func steersByPrompting(isTaken: Bool) async throws {
        let (client, transport) = try await open("{}", steersByPrompting: true)
        let heard = Task { await client.updates.reduce(into: "") { $0 += words($1) } }
        _ = try await client.newSession(cwd: "/tmp", mcpServers: [])
        let turn  = Task { try await client.prompt(sessionID: "new", blocks: [.text("one")]) }
        let one   = try #require(await prompt("one", on: transport))
        let steer = Task { await client.steer(sessionID: "new", blocks: [.text("two")]) }
        let two   = try #require(await prompt("two", on: transport))
        // Whoever asked may be gone: what the agent took must still not be sent twice.
        steer.cancel()
        func say(_ message: String, _ text: String) async {
            await transport.emitRaw(Data(#"{"method":"session/update","params":{"sessionId":"new","update":{"sessionUpdate":"agent_message_chunk","messageId":"\#(message)","content":{"type":"text","text":"\#(text)"}}}}"#.utf8))
        }
        if isTaken {
            await transport.emitRaw(Data(#"{"id":\#(one),"result":{"stopReason":"end_turn"}}"#.utf8))
        } else {
            await transport.emitRaw(Data(#"{"id":\#(two),"error":{"code":-32603,"message":"Can't add this prompt"}}"#.utf8))
        }
        #expect(await steer.value == isTaken)
        await say("a", "first ")
        await say("a", "words")
        await say("b", "more")
        await transport.emitRaw(Data(#"{"id":\#(isTaken ? two : one),"result":{"stopReason":"end_turn"}}"#.utf8))
        #expect(try await turn.value == "end_turn")
        await client.disconnect()
        #expect(await heard.value == "first words|more<end_turn>")
    }

    @Test("A stop never overtakes the words it stops, and a disconnect leaves nobody waiting")
    func stopsAfterItsWords() async throws {
        let (client, transport) = try await open("{}", steersByPrompting: true)
        let turn = Task { try await client.prompt(sessionID: "new", blocks: [.text("one")]) }
        _ = try #require(await prompt("one", on: transport))
        var steers: [Task<Bool, Never>] = []
        for _ in 0..<20 {
            // At once, so that the words are with the client before the stop is.
            steers.append(Task.immediate { await client.steer(sessionID: "new", blocks: [.text("more")]) })
            try await client.cancel(sessionID: "new")
        }
        let sent = await transport.sentMessages().compactMap { $0["method"]?.stringValue }.dropFirst(2)
        #expect(sent.prefix(40) == (0..<40).map { $0.isMultiple(of: 2) ? "session/prompt" : "session/cancel" }[...])
        await client.disconnect()
        for steer in steers { #expect(await steer.value == false) }
        await #expect(throws: ProviderError.cancelled) { try await turn.value }
    }

    @Test("A stop the agent missed is said once more, and none is said of a turn that is over")
    func repeatsAStop() async throws {
        let (client, transport) = try await open("{}")
        _ = try await client.newSession(cwd: "/tmp", mcpServers: [])
        func stops() async -> Int { await transport.sentMessages().count { $0["method"]?.stringValue == "session/cancel" } }
        for (text, isMissed) in [("one", false), ("two", true)] {
            let before = await stops()
            let turn   = Task { try await client.prompt(sessionID: "new", blocks: [.text(text)]) }
            let id     = try #require(await prompt(text, on: transport))
            try await client.cancel(sessionID: "new")
            if isMissed { try await Task.sleep(for: .milliseconds(1300)) }
            await transport.emitRaw(Data(#"{"id":\#(id),"result":{"stopReason":"cancelled"}}"#.utf8))
            #expect(try await turn.value == "cancelled")
            #expect(await stops() == before + (isMissed ? 2 : 1))
        }
    }
}
