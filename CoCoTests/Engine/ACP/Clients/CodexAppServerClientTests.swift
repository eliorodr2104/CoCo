#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// What only showed when talking to the real `codex app-server`: turns have to be named before they can be stopped, and
/// some of what is said of one comes after its end.
struct CodexAppServerClientTests {

    /// Answers every request, but leaves the turns to the test.
    private func open(asking handler: (any ProviderPermissionHandling)? = nil) async throws -> (CodexAppServerClient, ScriptedACPTransport) {
        let transport = ScriptedACPTransport { message, transport in
            guard let id = message["id"]?.intValue, message["method"] != nil else { return }
            await transport.emitRaw(Data(#"{"id":\#(id),"result":{"thread":{"id":"t"}}}"#.utf8))
        }
        let client = CodexAppServerClient(transport: transport, permissionHandler: handler)
        try await client.connect()
        #expect(try await client.openSession(cwd: "/tmp", mcpServers: [], from: .new) == OpenedSession(id: "t", remembers: false))
        return (client, transport)
    }

    private func say(_ transport: ScriptedACPTransport, _ method: String, _ params: String) async {
        await transport.emitRaw(Data(#"{"method":"\#(method)","params":{"threadId":"t",\#(params)}}"#.utf8))
    }

    /// The first message with `method`, once it was sent; nil when it is not in time.
    private func sent(_ method: String, on transport: ScriptedACPTransport) async -> JSONValue? {
        let limit = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < limit {
            if let message = await transport.sentMessages().first(where: { $0["method"]?.stringValue == method }) { return message }
            await Task.yield()
        }
        return nil
    }

    /// How `turn` ends, or nil when it does not: a test is to fail then, not to hang.
    private func outcome(of turn: Task<String, any Error>) async -> Result<String, any Error>? {
        let (ends, end) = AsyncStream<Result<String, any Error>?>.makeStream()
        Task { end.yield(await turn.result) }
        Task {
            try? await Task.sleep(for: .seconds(5))
            end.yield(nil)
        }
        return await ends.first { _ in true } ?? nil
    }

    @Test("A stop that comes before Codex named the turn is told as soon as it does")
    func stopsATurnWithoutAName() async throws {
        let (client, transport) = try await open()
        let turn = Task { try await client.prompt(sessionID: "t", blocks: [.text("go")]) }
        _ = await sent("turn/start", on: transport)
        try await client.cancel(sessionID: "t")
        #expect(await client.steer(sessionID: "t", blocks: [.text("more")]) == false)
        #expect(await transport.sentMessages().contains { $0["method"]?.stringValue == "turn/interrupt" } == false)

        await say(transport, "turn/started", #""turn":{"id":"1"}"#)
        #expect(await sent("turn/interrupt", on: transport)?["params"]?["turnId"]?.stringValue == "1")
        // Without it the command that was running goes on.
        #expect(await sent("thread/backgroundTerminals/clean", on: transport) != nil)
        await say(transport, "turn/completed", #""turn":{"id":"1","status":"interrupted"}"#)
        #expect(try await outcome(of: turn)?.get() == "cancelled")
    }

    @Test("A turn tells its own words and costs what the total grew by, whatever comes late of the one before")
    func keepsTurnsApart() async throws {
        let (client, transport) = try await open()
        let heard = Task { await client.updates.reduce(into: "") { if case .agentMessageChunk(_, let text) = $1 { $0 += text } } }
        func total(_ turn: String, read: Int, cached: Int, wrote: Int) async {
            let total = #"{"inputTokens":\#(read),"cachedInputTokens":\#(cached),"outputTokens":\#(wrote)}"#
            await say(transport, "thread/tokenUsage/updated", #""turnId":"\#(turn)","tokenUsage":{"total":\#(total),"last":{"totalTokens":9},"modelContextWindow":100}"#)
        }
        for (number, words) in [("1", "one "), ("2", "two ")] {
            let turn = Task { try await client.prompt(sessionID: "t", blocks: [.text(words)]) }
            while await transport.sentMessages().filter({ $0["method"]?.stringValue == "turn/start" }).count < Int(number)! { await Task.yield() }
            await say(transport, "turn/started", #""turn":{"id":"\#(number)"}"#)
            await say(transport, "item/agentMessage/delta", #""turnId":"0","delta":"late ""#)
            await say(transport, "item/agentMessage/delta", #""turnId":"\#(number)","delta":"\#(words)""#)
            await total(number, read: number == "1" ? 100 : 250, cached: number == "1" ? 40 : 160, wrote: number == "1" ? 5 : 12)
            await say(transport, "turn/completed", #""turn":{"id":"\#(number)","status":"completed"}"#)
            #expect(try await outcome(of: turn)?.get() == "end_turn")
        }
        let usage = await client.lastTurnUsage(for: "t")
        #expect([usage?.inputTokens, usage?.cachedTokens, usage?.outputTokens] == [30, 120, 7])
        #expect([usage?.contextTokens, usage?.contextWindow] == [9, 100])
        await client.disconnect()
        #expect(await heard.value == "one two ")
    }

    @Test("What Codex wants to run is asked, and its answer is the person's", arguments: [("accept", "accept"), (nil, "decline")])
    func asksBeforeItRuns(choice: String?, decision: String) async throws {
        let handler = RecordingPermissionHandler { _ in choice }
        let (client, transport) = try await open(asking: handler)
        let turn = Task { try await client.prompt(sessionID: "t", blocks: [.text("go")]) }
        _ = await sent("turn/start", on: transport)
        await say(transport, "turn/started", #""turn":{"id":"1"}"#)
        await transport.emitRaw(Data(#"{"id":77,"method":"item/commandExecution/requestApproval","params":{"threadId":"t","turnId":"1","itemId":"c","command":"rm x","cwd":"/tmp"}}"#.utf8))
        while await transport.sentMessages().contains(where: { $0["result"]?["decision"] != nil }) == false, !Task.isCancelled { await Task.yield() }
        let answer = await transport.sentMessages().first { $0["result"]?["decision"] != nil }
        #expect(answer?["id"]?.intValue == 77 && answer?["result"]?["decision"]?.stringValue == decision)
        #expect(await handler.requests().map(\.toolCall?.command) == ["rm x"])

        // Disconnecting ends the turn under way.
        await client.disconnect()
        await #expect(throws: ProviderError.processNotRunning) { try await outcome(of: turn)?.get() }
    }

    /// Through the protocol, as the registry hands it out: a method that only looks like the one asked for would give
    /// way to the default without a word.
    @Test("Every ability is there through the protocol", arguments: [
        (SessionOrigin.new, "thread/start", false), (.resume("old"), "thread/resume", true), (.fork("old"), "thread/fork", true),
    ])
    func answersThroughTheProtocol(origin: SessionOrigin, method: String, remembers: Bool) async throws {
        let (codex, transport) = try await open()
        let client: any ProviderClientProtocol = codex
        let known = await transport.sentCount()
        let servers = [
            MCPServerConfig(name: "My Server", transport: .stdio(command: "mcp", args: ["-v"], env: ["K": "1"])),
            MCPServerConfig(name: "My_Server", transport: .http(url: try #require(URL(string: "https://example.com/mcp")), headers: ["A": "b"])),
        ]
        #expect(try await client.openSession(cwd: "/work", mcpServers: servers, from: origin) == OpenedSession(id: "t", remembers: remembers))

        let opening = try #require(await transport.sentMessages().dropFirst(known).first)
        let params  = opening["params"]
        #expect(opening["method"]?.stringValue == method)
        #expect(params?["threadId"]?.stringValue == (remembers ? "old" : nil))
        // Whatever the person's own settings say, theirs is the decision.
        #expect(params?["approvalPolicy"]?.stringValue == "on-request" && params?["approvalsReviewer"]?.stringValue == "user")
        #expect(params?["sandbox"]?.stringValue == "workspace-write")
        let injected = params?["config"]?["mcp_servers"]
        #expect(injected?["My_Server"]?["command"]?.stringValue == "mcp" && injected?["My_Server"]?["env"]?["K"]?.stringValue == "1")
        #expect(injected?["My_Server_"]?["url"]?.stringValue == "https://example.com/mcp")

        try await client.configureSession(sessionID: "t", selection: ModelSelection(provider: .codex, model: "m", effort: .high))
        #expect(await client.sessionOptions(sessionID: "t").modelID == "m")
        #expect(await client.remoteSessionID(for: "t") == "t")
        guard case .ready(_, let capabilities) = await client.connectionState() else { return #expect(Bool(false), "Not ready") }
        #expect(capabilities.steering && capabilities.supportsMCPHTTP && !capabilities.supportsMCPSSE)

        let turn = Task { try await client.prompt(sessionID: "t", blocks: [.text("go")]) }
        let start = await sent("turn/start", on: transport)?["params"]
        #expect(start?["model"]?.stringValue == "m" && start?["effort"]?.stringValue == "high")
        await say(transport, "turn/started", #""turn":{"id":"1"}"#)
        // Taken once the turn has its name, which is read in its own time.
        let limit = ContinuousClock.now + .seconds(5)
        var isTaken = false
        while !isTaken, ContinuousClock.now < limit { isTaken = await client.steer(sessionID: "t", blocks: [.text("more")]) }
        #expect(isTaken)
        #expect(await sent("turn/steer", on: transport)?["params"]?["expectedTurnId"]?.stringValue == "1")
        await say(transport, "turn/completed", #""turn":{"id":"1","status":"completed"}"#)
        #expect(try await outcome(of: turn)?.get() == "end_turn")
        await client.disconnect()
    }

    @Test("Every turn says when Codex is to ask, and a stricter policy goes when it is chosen no more")
    func asksByThePolicyChosen() async throws {
        let (client, transport) = try await open()
        #expect(await client.sessionOptions(sessionID: "t").permissionModes?.offered.map(\.id) == ["on-request", "untrusted"])
        for (number, mode) in [nil, "untrusted", nil].enumerated() {
            try await client.configureSession(sessionID: "t", selection: ModelSelection(provider: .codex, model: "", permissionMode: mode))
            let turn = Task { try await client.prompt(sessionID: "t", blocks: [.text("go")]) }
            while await transport.sentMessages().count(where: { $0["method"]?.stringValue == "turn/start" }) <= number { await Task.yield() }
            await say(transport, "turn/started", #""turn":{"id":"\#(number)"}"#)
            await say(transport, "turn/completed", #""turn":{"id":"\#(number)","status":"completed"}"#)
            #expect(try await outcome(of: turn)?.get() == "end_turn")
        }
        let turns = await transport.sentMessages().filter { $0["method"]?.stringValue == "turn/start" }
        #expect(turns.map { $0["params"]?["approvalPolicy"]?.stringValue } == ["on-request", "untrusted", "on-request"])
        // The sandbox and the reviewer stay those of the thread.
        #expect(turns.allSatisfy { $0["params"]?["sandboxPolicy"] == nil && $0["params"]?["approvalsReviewer"] == nil })

        await #expect(throws: ProviderError.self) {
            try await client.configureSession(sessionID: "t", selection: ModelSelection(provider: .codex, model: "", permissionMode: "never"))
        }
        await client.disconnect()
    }

    @Test("What is lost begins anew, and says so")
    func beginsAnew() async throws {
        let (client, transport) = try await open()
        await transport.setSendHandler { message, transport in
            guard let id = message["id"]?.intValue else { return }
            let isLost = message["method"]?.stringValue == "thread/resume"
            await transport.emitRaw(Data((isLost ? #"{"id":\#(id),"error":{"code":-32600,"message":"no rollout found"}}"# : #"{"id":\#(id),"result":{"thread":{"id":"new"}}}"#).utf8))
        }
        #expect(try await client.openSession(cwd: "/tmp", mcpServers: [], from: .resume("gone")) == OpenedSession(id: "new", remembers: false))
    }

    @Test("A turn stopped before it began is not sent")
    func dropsAStoppedTurn() async throws {
        let (client, transport) = try await open()
        let turn = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await client.prompt(sessionID: "t", blocks: [.text("go")])
        }
        #expect(try await outcome(of: turn)?.get() == "cancelled")
        #expect(await transport.sentMessages().contains { $0["method"]?.stringValue == "turn/start" } == false)
    }

    /// As the real one asks: files by the item that came before, an MCP tool as a form of its server.
    @Test("A card says which files, and which tool with what", arguments: [
        (
            #"{"id":77,"method":"item/fileChange/requestApproval","params":{"threadId":"t","turnId":"1","itemId":"f"}}"#,
            "accept", "/etc/hosts", #"{"decision":"accept"}"#
        ),
        (
            #"{"id":77,"method":"item/commandExecution/requestApproval","params":{"threadId":"t","turnId":"1","itemId":"c","networkApprovalContext":{"host":"example.com","protocol":"https"}}}"#,
            "decline", "Connect to example.com", #"{"decision":"decline"}"#
        ),
        (
            #"{"id":77,"method":"mcpServer/elicitation/request","params":{"threadId":"t","turnId":"1","serverName":"db","mode":"form","_meta":{"codex_approval_kind":"mcp_tool_call","tool_name":"drop","tool_params":{"table":"a/b"}}}}"#,
            "acceptForSession", #"db: drop {"table":"a/b"}"#, #"{"action":"accept","content":{},"_meta":{"persist":"session"}}"#
        ),
        (
            #"{"id":77,"method":"mcpServer/elicitation/request","params":{"threadId":"t","turnId":"1","serverName":"db","mode":"form","_meta":{"codex_approval_kind":"mcp_tool_call","tool_name":"drop","tool_params":{}}}}"#,
            nil, "db: drop", #"{"action":"decline"}"#
        ),
    ] as [(String, String?, String, String)])
    func saysWhatIsAsked(question: String, choice: String?, heading: String, answer: String) async throws {
        let handler = RecordingPermissionHandler { _ in choice }
        let (client, transport) = try await open(asking: handler)
        let turn = Task { try await client.prompt(sessionID: "t", blocks: [.text("go")]) }
        _ = await sent("turn/start", on: transport)
        await say(transport, "turn/started", #""turn":{"id":"1"}"#)
        await say(transport, "item/started", #""turnId":"1","item":{"type":"fileChange","id":"f","status":"inProgress","changes":[{"path":"/etc/hosts","kind":{"type":"update"}}]}"#)
        await transport.emitRaw(Data(question.utf8))

        let limit = ContinuousClock.now + .seconds(5)
        var reply: JSONValue?
        while reply == nil, ContinuousClock.now < limit {
            reply = await transport.sentMessages().first { $0["id"]?.intValue == 77 }
            await Task.yield()
        }
        #expect(reply?["result"] == (try JSONDecoder().decode(JSONValue.self, from: Data(answer.utf8))))
        #expect(await handler.requests().map(\.toolCall?.heading) == [heading])
        await client.disconnect()
        _ = await outcome(of: turn)
    }

    @Test("A turn tells its plan, its edits, what a command prints and what went wrong, and no secret")
    func tellsRicherTurns() async throws {
        let (client, transport) = try await open()
        let servers = [MCPServerConfig(name: "db", transport: .stdio(command: "mcp", args: [], env: ["PASS": "hunter-two"]))]
        _ = try await client.openSession(cwd: "/tmp", mcpServers: servers, from: .new)
        // Before any turn, and one of them comes up after all.
        await say(transport, "mcpServer/startupStatus/updated", #""name":"db","status":"failed","error":"login hunter-two refused""#)
        await say(transport, "mcpServer/startupStatus/updated", #""name":"slow","status":"failed","error":"timeout""#)
        await say(transport, "mcpServer/startupStatus/updated", #""name":"slow","status":"ready""#)
        await transport.emitRaw(Data(#"{"method":"account/rateLimits/updated","params":{"rateLimits":{"limitId":"codex","primary":{"usedPercent":40,"windowDurationMins":300},"secondary":{"usedPercent":7,"windowDurationMins":10080}}}}"#.utf8))
        await transport.emitRaw(Data(#"{"method":"account/rateLimits/updated","params":{"rateLimits":{"primary":{"usedPercent":41,"windowDurationMins":300}}}}"#.utf8))
        await transport.emitRaw(Data(#"{"method":"account/rateLimits/updated","params":{"rateLimits":{"limitId":"other","primary":{"usedPercent":99,"windowDurationMins":300}}}}"#.utf8))

        var updates = await client.updates.makeAsyncIterator()
        var limits: [[Double]] = []
        while limits.count < 2, let update = await updates.next() {
            if case .limitsUpdated(let known) = update { limits.append(known.windows.map(\.used)) }
        }
        #expect(limits == [[0.4, 0.07], [0.41, 0.07]])

        let turn = Task { try await client.prompt(sessionID: "t", blocks: [.text("go")]) }
        _ = await sent("turn/start", on: transport)
        await say(transport, "turn/started", #""turn":{"id":"1"}"#)
        await say(transport, "turn/plan/updated", #""turnId":"1","plan":[{"step":"Look","status":"completed"},{"step":"Fix","status":"inProgress"},{"step":"Test","status":"pending"}]"#)
        await say(transport, "item/started", #""turnId":"1","item":{"type":"commandExecution","id":"c","command":"make","status":"inProgress"}"#)
        for piece in ["one\\n", "two\\n"] { await say(transport, "item/commandExecution/outputDelta", #""turnId":"1","itemId":"c","delta":"\#(piece)""#) }
        await say(transport, "error", #""turnId":"1","willRetry":true,"error":{"message":"Reconnecting... 1/5"}"#)
        await say(transport, "error", #""turnId":"1","willRetry":false,"error":{"message":"Told by the end of the turn"}"#)
        await say(transport, "model/rerouted", #""turnId":"1","fromModel":"a","toModel":"b","reason":"highRiskCyberActivity""#)

        var told: [ProviderSessionUpdate] = []
        while told.count < 6, let update = await updates.next() { told.append(update) }
        #expect(told[0] == .notice(sessionID: "t", .serverFailed("db", reason: "login \(SecretRedaction.mark) refused", hiding: [])))
        #expect(told[1] == .plan(sessionID: "t", entries: [PlanStep("Look", .completed), PlanStep("Fix", .inProgress), PlanStep("Test")]))
        #expect(told[3] == .notice(sessionID: "t", .retrying("Reconnecting... 1/5")))
        #expect(told[4] == .notice(sessionID: "t", .modelChanged(from: "a", to: "b")))
        // Both pieces at once, and only the end of what is printed.
        guard case .toolCallUpdate(_, let call) = told[5] else { return #expect(Bool(false), "No output") }
        #expect(call.toolCallID == "c" && call.status == .inProgress && call.output == "one\ntwo\n")

        await say(transport, "item/commandExecution/outputDelta", #""turnId":"1","itemId":"c","delta":"late""#)
        await say(transport, "item/completed", #""turnId":"1","item":{"type":"commandExecution","id":"c","command":"make","status":"completed","aggregatedOutput":"all","exitCode":0}"#)
        await say(transport, "item/completed", #""turnId":"1","item":{"type":"fileChange","id":"f","status":"completed","changes":[{"path":"a.txt","kind":{"type":"update"},"diff":"@@ -1 +1 @@\n-old\n+new\n"}]}"#)
        guard case .toolCallUpdate(_, let done)? = await updates.next(), case .toolCallUpdate(_, let edit)? = await updates.next() else {
            return #expect(Bool(false), "Not told")
        }
        #expect(done.status == .completed && done.output == "all")
        #expect(edit.diff.flatMap(ToolDiff.init)?.lines.suffix(2) == [.init(kind: .deletion, text: "old"), .init(kind: .addition, text: "new")])
        // What was still untold of the command is not told after its end.
        try await Task.sleep(for: .milliseconds(250))
        await say(transport, "turn/completed", #""turn":{"id":"1","status":"completed"}"#)
        #expect(await updates.next() == .turnCompleted(sessionID: "t", stopReason: "end_turn"))
        _ = await outcome(of: turn)
        await client.disconnect()
    }
}
#endif
