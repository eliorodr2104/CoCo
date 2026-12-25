#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// What only showed when talking to the real `claude`: when a turn is over, and which session a chat goes on in.
struct ClaudeSessionClientTests {

    /// Every process the client starts. Each says yes to what the client asks, and else what a test makes it say.
    private final class Claude: Sendable {

        private let runs = Mutex<[(arguments: [String], transport: ScriptedACPTransport)]>([])
        /// It has none of the sessions it is to resume.
        private let forgets: Bool

        var launches : [[String]] { runs.withLock { $0.map(\.arguments) } }
        var processes: [ScriptedACPTransport] { runs.withLock { $0.map(\.transport) } }
        var process  : ScriptedACPTransport { processes[processes.count - 1] }

        init(forgets: Bool = false) {
            self.forgets = forgets
        }

        /// As the app knows it: a method the protocol has a default for would else hide a wrong signature.
        func client(asking handler: (any ACPPermissionHandling)? = nil) -> any ACPClientProtocol {
            ClaudeSessionClient(executable: "/bin/sh", permissionHandler: handler) { arguments, _ in
                let answer    = self.forgets && arguments.contains("--resume") ? #""subtype":"error","error":"No conversation found""# : #""subtype":"success","response":{}"#
                let transport = ScriptedACPTransport { message, transport in
                    guard message["type"]?.stringValue == "control_request", let id = message["request_id"]?.stringValue else { return }
                    await transport.emitRaw(Data(#"{"type":"control_response","response":{"request_id":"\#(id)",\#(answer)}}"#.utf8))
                }
                self.runs.withLock { $0.append((arguments, transport)) }
                return transport
            }
        }

        func say(_ lines: String...) async {
            for line in lines { await process.emitRaw(Data(line.utf8)) }
        }

        /// The ID of the message with `text`, once it was sent.
        func message(_ text: String) async -> String {
            while !Task.isCancelled {
                let sent = await process.sentMessages().first { $0["message"]?["content"]?.arrayValue?.first?["text"]?.stringValue == text }
                if let id = sent?["uuid"]?.stringValue { return id }
                await Task.yield()
            }
            return ""
        }

        /// What the process was told of the request `id`, once it was.
        func reply(to id: String) async -> JSONValue? {
            while !Task.isCancelled {
                let sent = await process.sentMessages().first { $0["response"]?["request_id"]?.stringValue == id }
                if let sent { return sent["response"] }
                await Task.yield()
            }
            return nil
        }

        func answer(_ text: String, in session: String, spending tokens: Int = 1) async {
            await say(Self.lifecycle(await message(text), "started"), Self.lifecycle(await message(text), "completed"), Self.result(session, tokens))
        }

        static func lifecycle(_ message: String, _ state: String) -> String {
            #"{"type":"command_lifecycle","command_uuid":"\#(message)","state":"\#(state)"}"#
        }

        static func result(_ session: String, _ tokens: Int) -> String {
            #"{"type":"result","session_id":"\#(session)","stop_reason":"end_turn","usage":{"input_tokens":\#(tokens),"cache_read_input_tokens":0,"output_tokens":\#(tokens)}}"#
        }
    }

    private func open(_ claude: Claude, asking handler: (any ACPPermissionHandling)? = nil) async throws -> (any ACPClientProtocol, String) {
        let client = claude.client(asking: handler)
        try await client.connect()
        return (client, try await client.openSession(cwd: "/tmp", mcpServers: [], from: .new).id)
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

    @Test("A turn is over once all that was said in it was dealt with, and it cost what all of it did")
    func endsWithTheLastThingSaid() async throws {
        let claude = Claude()
        let (client, id) = try await open(claude)
        let turn = Task { try await client.prompt(sessionID: id, blocks: [.text("one")]) }
        _ = await claude.message("one")
        #expect(await client.steer(sessionID: id, blocks: [.text("two")]))
        await claude.answer("one", in: id, spending: 10)
        while await client.lastTurnUsage(for: id) == nil { await Task.yield() }
        for _ in 0..<100 { await Task.yield() }
        // A result came, and the turn still takes more.
        try #require(await client.steer(sessionID: id, blocks: [.text("three")]))
        await claude.answer("two", in: id, spending: 5)
        await claude.answer("three", in: id, spending: 2)
        #expect(try await outcome(of: turn)?.get() == "end_turn")
        #expect(await client.lastTurnUsage(for: id)?.outputTokens == 17)
        #expect(await client.steer(sessionID: id, blocks: [.text("late")]) == false)
    }

    @Test("What is stopped before Claude read it is over too, though no result comes")
    func endsWithoutAResult() async throws {
        let claude = Claude()
        let (client, id) = try await open(claude)
        let turn    = Task { try await client.prompt(sessionID: id, blocks: [.text("one")]) }
        let message = await claude.message("one")
        try await client.cancel(sessionID: id)
        await claude.say(Claude.lifecycle(message, "cancelled"))
        #expect(try await outcome(of: turn)?.get() == "cancelled")
    }

    @Test("Disconnecting ends the turn under way, and its process")
    func endsWhenDisconnected() async throws {
        let claude = Claude()
        let (client, id) = try await open(claude)
        let turn = Task { try await client.prompt(sessionID: id, blocks: [.text("one")]) }
        _ = await claude.message("one")
        await client.disconnect()
        await #expect(throws: ACPError.cancelled) { try await outcome(of: turn)?.get() }
        #expect(await claude.process.didStop())
        await #expect(throws: ACPError.processNotRunning) { try await client.newSession(cwd: "/tmp", mcpServers: []) }
    }

    @Test("What Claude has no more begins anew, and the process that looked for it is gone")
    func beginsAnewWhatIsLost() async throws {
        let claude = Claude(forgets: true)
        let client = claude.client()
        try await client.connect()
        let opened = try await client.openSession(cwd: "/tmp", mcpServers: [], from: .resume("lost"))
        #expect(!opened.remembers)
        #expect(claude.launches.map { Array($0.suffix(2)) } == [["--resume", "lost"], ["--session-id", opened.id]])
        #expect(await claude.processes[0].didStop())
        #expect(await claude.processes[1].didStop() == false)
    }

    @Test("A cleared chat goes on in the session Claude began for it, not in the one it was to forget")
    func followsAClearedChat() async throws {
        let claude = Claude()
        let (client, id) = try await open(claude)
        #expect(claude.launches == [Array(claude.launches[0].dropLast(2)) + ["--session-id", id]])
        let turn = Task { try await client.prompt(sessionID: id, blocks: [.text("/clear")]) }
        await claude.answer("/clear", in: "cleared")
        _ = try #require(await outcome(of: turn)).get()
        #expect(await client.remoteSessionID(for: id) == "cleared")

        await claude.process.closeIncoming()
        while claude.launches.count < 2 { try? await client.configureSession(sessionID: id, selection: ModelSelection(provider: .claudeCode, model: "")) }
        #expect(claude.launches[1].suffix(2) == ["--resume", "cleared"])
    }

    @Test("Claude reads what is attached without asking, and not what a link in it leads to")
    func readsWhatIsAttached() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "coco-attached-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let box = folder.appending(path: "box")
        try FileManager.default.createDirectory(at: box, withIntermediateDirectories: true)
        try Data("in".utf8).write(to: box.appending(path: "in.txt"))
        try Data("out".utf8).write(to: folder.appending(path: "out.txt"))
        try FileManager.default.createSymbolicLink(at: box.appending(path: "link.txt"), withDestinationURL: folder.appending(path: "out.txt"))

        let claude  = Claude()
        let handler = RecordingPermissionHandler { _ in nil }
        let (client, id) = try await open(claude, asking: handler)
        let turn = Task { try await client.prompt(sessionID: id, blocks: [.text("read"), .resourceLink(uri: box.absoluteString, name: "box", mimeType: nil)]) }
        _ = await claude.message("read")
        for name in ["in.txt", "link.txt"] {
            let path = box.appending(path: name).path
            await claude.say(#"{"type":"control_request","request_id":"\#(name)","request":{"subtype":"can_use_tool","tool_name":"Read","input":{"file_path":"\#(path)"}}}"#)
        }
        #expect(await claude.reply(to: "in.txt")?["response"]?["behavior"]?.stringValue == "allow")
        #expect(await claude.reply(to: "link.txt")?["response"]?["behavior"]?.stringValue == "deny")
        #expect(await handler.requests().map(\.toolCall?.title) == [box.appending(path: "link.txt").path])
        await claude.answer("read", in: id)
        _ = try #require(await outcome(of: turn)).get()
    }

    @Test("Two idle chats keep their process, and one that gave it up goes on with its model where it was")
    func keepsTwoWarm() async throws {
        let claude = Claude()
        let client = claude.client()
        try await client.connect()
        var ids: [String] = []
        for number in 0..<3 {
            let id = try await client.openSession(cwd: "/tmp", mcpServers: [], from: .new).id
            ids.append(id)
            try await client.configureSession(sessionID: id, selection: ModelSelection(provider: .claudeCode, model: "haiku"))
            let turn = Task { try await client.prompt(sessionID: id, blocks: [.text("\(number)")]) }
            await claude.answer("\(number)", in: id)
            #expect(try await outcome(of: turn)?.get() == "end_turn")
        }
        while await claude.processes[0].didStop() == false { await Task.yield() }
        #expect(await claude.processes[1].didStop() == false)
        #expect(await claude.processes[2].didStop() == false)

        let turn = Task { try await client.prompt(sessionID: ids[0], blocks: [.text("again")]) }
        while claude.launches.count < 4 { await Task.yield() }
        #expect(claude.launches[3].suffix(2) == ["--resume", ids[0]])
        await claude.answer("again", in: ids[0])
        #expect(try await outcome(of: turn)?.get() == "end_turn")
        #expect(await claude.processes[3].sentMessages().contains { $0["request"]?["model"]?.stringValue == "haiku" })
        while await claude.processes[1].didStop() == false { await Task.yield() }
        #expect(await claude.processes[2].didStop() == false)
    }

    @Test("A session Claude never read a message of has nothing to resume, and begins again")
    func beginsAgainWhatNeverBegan() async throws {
        let claude = Claude()
        let (client, id) = try await open(claude)
        await claude.process.closeIncoming()
        while claude.launches.count < 2 { try? await client.configureSession(sessionID: id, selection: ModelSelection(provider: .claudeCode, model: "")) }
        #expect(claude.launches[1].suffix(2) == ["--session-id", id])
    }

    @Test("A fork has an ID of its own, and a session opened a second time leaves no process behind")
    func forksAndReopens() async throws {
        let claude = Claude()
        let client = claude.client()
        try await client.connect()
        let fork = try await client.openSession(cwd: "/tmp", mcpServers: [], from: .fork("first"))
        #expect(fork.remembers && fork.id != "first")
        #expect(claude.launches[0].suffix(5) == ["--resume", "first", "--fork-session", "--session-id", fork.id])

        #expect(try await client.openSession(cwd: "/tmp", mcpServers: [], from: .resume("first")) == OpenedSession(id: "first", remembers: true))
        #expect(try await client.openSession(cwd: "/tmp", mcpServers: [], from: .resume("first")).remembers)
        #expect(await claude.processes[1].didStop())
        #expect(await claude.processes[2].didStop() == false)
    }

    @Test("A turn that was stopped before it was sent is not sent")
    func sendsNothingOnceStopped() async throws {
        let claude = Claude()
        let (client, id) = try await open(claude)
        let turn = Task {
            while !Task.isCancelled { await Task.yield() }
            return try await client.prompt(sessionID: id, blocks: [.text("one")])
        }
        turn.cancel()
        #expect(try await outcome(of: turn)?.get() == "cancelled")
        #expect(await claude.process.sentMessages().contains { $0["type"]?.stringValue == "user" } == false)
    }

    @Test("Claude begins by asking, and goes to another mode only when it is chosen")
    func setsTheChosenMode() async throws {
        let claude = Claude()
        let (client, id) = try await open(claude)
        func choose(_ mode: String?) async throws {
            try await client.configureSession(sessionID: id, selection: ModelSelection(provider: .claudeCode, model: "", permissionMode: mode))
        }
        func asked(of process: ScriptedACPTransport) async -> [String?] {
            await process.sentMessages().filter { $0["request"]?["subtype"]?.stringValue == "set_permission_mode" }.map { $0["request"]?["mode"]?.stringValue }
        }
        func say(isIn mode: String) async throws {
            await claude.say(#"{"type":"system","subtype":"status","status":null,"permissionMode":"\#(mode)"}"#)
            while await client.sessionOptions(sessionID: id).permissionModes?.current != mode { try await Task.sleep(for: .milliseconds(1)) }
        }
        try await choose(nil)
        #expect(await asked(of: claude.process).isEmpty)
        #expect(await client.sessionOptions(sessionID: id).permissionModes == .claude)

        // All edits were allowed in a card: that holds for the chat, though nothing was chosen in the composer.
        try await say(isIn: "acceptEdits")
        try await choose(nil)
        #expect(await asked(of: claude.process).isEmpty)

        try await choose("plan")
        try await say(isIn: "default")
        // The plan was approved, and the composer still says "Plan".
        try await choose("plan")
        try await choose(nil)
        #expect(await asked(of: claude.process) == ["plan", "plan", "default"])

        await #expect(throws: ACPError.self) { try await choose("bypassPermissions") }
        #expect(await asked(of: claude.process).count == 3)

        // A new process begins by asking, and is told again.
        try await choose("plan")
        await claude.process.closeIncoming()
        while claude.launches.count < 2 { try? await choose("plan") }
        try await choose("plan")
        let mode = try #require(claude.launches[1].firstIndex(of: "--permission-mode"))
        #expect(claude.launches[1][mode + 1] == "default")
        #expect(await asked(of: claude.process) == ["plan"])
        await client.disconnect()
    }

    @Test("Claude asks before a command, and what is allowed for the chat is that alone, and not saved on disk")
    func asksWithACard() async throws {
        let claude  = Claude()
        let handler = RecordingPermissionHandler { $0.options.first { $0.kind == .allowAlways }?.optionID }
        let (client, id) = try await open(claude, asking: handler)
        let mode = try #require(claude.launches[0].firstIndex(of: "--permission-mode"))
        #expect(claude.launches[0][mode + 1] == "default")
        #expect(claude.launches[0].contains("--permission-prompt-tool=stdio"))

        let suggestions = #"[{"type":"addRules","destination":"localSettings"},{"type":"setMode","mode":"acceptEdits","destination":"session"}]"#
        for (tool, input) in [("Bash", #"{"command":"make"}"#), ("Write", #"{"file_path":"/tmp/a"}"#)] {
            await claude.say(#"{"type":"control_request","request_id":"\#(tool)","request":{"subtype":"can_use_tool","tool_name":"\#(tool)","input":\#(input),"permission_suggestions":\#(suggestions)}}"#)
        }
        let command = await claude.reply(to: "Bash")?["response"]
        #expect(command?["behavior"]?.stringValue == "allow")
        #expect(command?["updatedPermissions"]?.arrayValue == [.object(["type": .string("addRules"), "destination": .string("session")])])
        #expect(await claude.reply(to: "Write")?["response"]?["updatedPermissions"]?.arrayValue?.count == 2)
        let asked = await handler.requests()
        #expect(asked.first { $0.toolCall?.kind == .execute }?.options.map(\.name) == ["Allow", "Allow for this chat", "Deny"])
        #expect(asked.first { $0.toolCall?.kind == .edit }?.options.map(\.name) == ["Allow", "Allow all edits in this chat", "Deny"])
        #expect(asked.allSatisfy { $0.sessionID == id })

        await claude.say(#"{"type":"control_request","request_id":"other","request":{"subtype":"elicitation"}}"#)
        #expect(await claude.reply(to: "other")?["subtype"]?.stringValue == "error")
        #expect(await handler.requests().count == 2)
        await client.disconnect()
    }

    private static let questions = #"[{"question":"Which one?","header":"Pick","options":[{"label":"A","description":"First"},{"label":"B"}]},{"question":"Which ones?","multiSelect":true,"options":[{"label":"C"},{"label":"D"}]}]"#

    /// Claude's request to ask `questions`, as `id`.
    private static func asks(_ id: String) -> String {
        #"{"type":"control_request","request_id":"\#(id)","request":{"subtype":"can_use_tool","tool_name":"AskUserQuestion","tool_use_id":"call-\#(id)","input":{"questions":\#(questions)}}}"#
    }

    @Test("Claude has its questions only where somebody is there to answer them")
    func hasItsQuestions() async throws {
        let claude = Claude()
        let person = ScriptedPerson()
        _ = try await open(claude, asking: person.bridge)
        #expect(!claude.launches[0].contains { $0.contains("AskUserQuestion") })
        _ = try await open(claude)
        #expect(claude.launches[1].contains("--disallowedTools=AskUserQuestion"))
    }

    @Test("Claude's questions are cards, and the answers go back by the words of the question")
    func asksQuestions() async throws {
        let claude = Claude()
        let person = ScriptedPerson(answers: [.picked("B"), .picked("C", "D", other: "and E")])
        let (client, id) = try await open(claude, asking: person.bridge)
        await claude.say(Self.asks("q"))
        let reply = await claude.reply(to: "q")
        #expect(reply?["subtype"]?.stringValue == "success")
        #expect(reply?["response"]?["behavior"]?.stringValue == "allow")
        let input = reply?["response"]?["updatedInput"]
        #expect(input?["answers"] == .object(["Which one?": .string("B"), "Which ones?": .string("C, D, and E")]))
        #expect(input?["questions"]?.arrayValue?.count == 2)
        #expect(person.sessions == [id, id])
        #expect(person.questions.map(\.kind) == [
            .question(
                prompt: "Which one?", detail: "Pick", options: [.init(id: "A", label: "A", detail: "First"), .init(id: "B", label: "B")],
                allowsMultipleSelection: false, allowsOther: true
            ),
            .question(
                prompt: "Which ones?", detail: nil, options: [.init(id: "C", label: "C"), .init(id: "D", label: "D")],
                allowsMultipleSelection: true, allowsOther: true
            ),
        ])
        await client.disconnect()
    }

    @Test("A question that is skipped is told as that, and the next one is not asked")
    func skipsQuestions() async throws {
        let claude = Claude()
        let person = ScriptedPerson(answers: [.cancelled])
        let (client, _) = try await open(claude, asking: person.bridge)
        await claude.say(Self.asks("q"))
        let answer = await claude.reply(to: "q")?["response"]
        #expect(answer?["behavior"]?.stringValue == "deny")
        #expect(answer?["message"]?.stringValue == "The person skipped the question.")
        #expect(person.questions.count == 1)
        await client.disconnect()
    }

    @Test("What Claude takes back is no card any more, and gets no answer; the other card stays")
    func withdrawsQuestions() async throws {
        let claude = Claude()
        let person = ScriptedPerson()
        let (client, id) = try await open(claude, asking: person.bridge)
        let turn = Task { try await client.prompt(sessionID: id, blocks: [.text("one")]) }
        _ = await claude.message("one")
        await claude.say(Self.asks("first"))
        _ = try #require(await person.question(1))
        await claude.say(Self.asks("second"))
        let second = try #require(await person.question(2))

        await claude.say(#"{"type":"control_cancel_request","request_id":"first"}"#)
        #expect(await person.outcome(1) == .cancelled)
        #expect(person.settled.count == 1)
        person.bridge.settle(second.id, with: .cancelled)
        #expect(await claude.reply(to: "second") != nil)
        #expect(await claude.process.sentMessages().contains { $0["response"]?["request_id"]?.stringValue == "first" } == false)
        #expect(person.questions.count == 2)

        // A permission goes the same way.
        await claude.say(#"{"type":"control_request","request_id":"run","request":{"subtype":"can_use_tool","tool_name":"Bash","input":{"command":"make"}}}"#)
        while person.bridge.pendingRequest == nil { await Task.yield() }
        await claude.say(#"{"type":"control_cancel_request","request_id":"run"}"#)
        while person.bridge.pendingRequest != nil { await Task.yield() }

        await claude.answer("one", in: id)
        #expect(try await outcome(of: turn)?.get() == "end_turn")
        await client.disconnect()
    }

    @Test("A question goes with the turn it was asked in", arguments: ["over", "disconnected", "process gone"])
    func questionsEndWithTheirTurn(ending: String) async throws {
        let claude = Claude()
        let person = ScriptedPerson()
        let (client, id) = try await open(claude, asking: person.bridge)
        let turn = Task { try await client.prompt(sessionID: id, blocks: [.text("one")]) }
        _ = await claude.message("one")
        await claude.say(Self.asks("q"))
        _ = try #require(await person.question())
        switch ending {
        case "over":         await claude.answer("one", in: id)
        case "disconnected": await client.disconnect()
        default:             await claude.process.closeIncoming()
        }
        #expect(await person.outcome() == .cancelled)
        _ = await outcome(of: turn)
        #expect(person.questions.count == 1)
        await client.disconnect()
    }

    @Test("Words are told once, also when they come whole, and a thought kept secret is none")
    func tellsWordsOnce() async throws {
        let claude = Claude()
        let (client, id) = try await open(claude)
        await claude.say(
            #"{"type":"stream_event","event":{"delta":{"type":"thinking_delta","thinking":""}}}"#,
            #"{"type":"assistant","message":{"content":[{"type":"thinking","thinking":""}]}}"#,
            #"{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"streamed"}}}"#,
            #"{"type":"assistant","message":{"content":[{"type":"text","text":"streamed"}]}}"#,
            #"{"type":"assistant","message":{"content":[{"type":"text","text":"whole"}]}}"#,
            #"{"type":"assistant","error":"rate_limit","message":{"content":[{"type":"text","text":"told as an error"}]}}"#
        )
        var told: [ACPSessionUpdate] = []
        for await update in client.updates {
            if case .connectionStateChanged = update { continue }
            told.append(update)
            if told.count == 5 { break }
        }
        #expect(told == [
            .agentMessageChunk(sessionID: id, text: "streamed"), .agentMessageEnded(sessionID: id),
            .agentMessageChunk(sessionID: id, text: "whole"), .agentMessageEnded(sessionID: id),
            .agentMessageEnded(sessionID: id),
        ])
        await client.disconnect()
    }

    /// As Claude Code 2.1.353 says them, but for what a test has no use for.
    @Test("Servers that failed, requests sent again, another model, edits, limits and costs are told as they come")
    func tellsRicherTurns() async throws {
        let claude = Claude()
        let (client, id) = try await open(claude)
        let turn = Task { try await client.prompt(sessionID: id, blocks: [.text("one")]) }
        _ = await claude.message("one")
        let greeting = #"{"type":"system","subtype":"init","mcp_servers":[{"name":"broken","status":"failed"},{"name":"fine","status":"connected"}],"mcp_server_errors":[{"name":"invalid","type":"invalid_config","message":"bad header Authorization: Bearer abc123"}]}"#
        await claude.say(
            // Each turn begins with it, and what is known is not told again.
            greeting, greeting,
            #"{"type":"system","subtype":"api_retry","attempt":2,"max_retries":10,"retry_delay_ms":527,"error_status":529,"error":"overloaded"}"#,
            #"{"type":"system","subtype":"model_refusal_fallback","scope":"local","original_model":"a","fallback_model":"b"}"#,
            #"{"type":"system","subtype":"model_refusal_fallback","scope":"session","original_model":"a","fallback_model":"b"}"#,
            #"{"type":"rate_limit_event","rate_limit_info":{"status":"rejected","unifiedWindows":{"five_hour":{"utilization":1}}}}"#,
            #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"e","name":"Edit","input":{"file_path":"/a.txt"}}]}}"#,
            #"{"type":"user","message":{"content":[{"tool_use_id":"e","type":"tool_result","content":"done"}]},"tool_use_result":{"filePath":"/a.txt","structuredPatch":[{"oldStart":1,"oldLines":2,"newStart":1,"newLines":2,"lines":[" one","-two","+TWO"]}]}}"#,
            #"{"type":"result","total_cost_usd":0.25,"usage":{}}"#
        )
        var told : [String] = []
        var edits: [ToolDiff] = []
        for await update in client.updates {
            switch update {
            case .notice(_, let notice):       told.append(notice.text)
            case .limitsUpdated(let limits):   told.append("limits \(limits.windows.map(\.used))")
            case .costUpdated(_, let cost):    told.append("cost \(cost.amount) \(cost.currency)")
            case .toolCallUpdate(_, let call): edits += [call.diff.flatMap(ToolDiff.init)].compactMap(\.self)
            default:                           break
            }
            if told.last?.hasPrefix("cost") == true { break }
        }
        #expect(Set(told.prefix(2)) == [
            "MCP server “broken” is not available",
            "MCP server “invalid” is not available: bad header Authorization: Bearer [hidden]",
        ])
        #expect(told.dropFirst(2) == [
            "Trying again (2 of 10): the model is overloaded", "Model changed from a to b", "limits [1.0]", "Plan limit reached", "cost 0.25 USD",
        ])
        #expect(edits.map(\.added) == [1] && edits.map(\.removed) == [1])
        #expect(await client.lastTurnUsage(for: id)?.cost == AgentCost(amount: 0.25, currency: "USD"))
        await client.disconnect()
        _ = await outcome(of: turn)
    }

    @Test("The registry answers for Claude's own command line with this client")
    func isWhatTheRegistryBuilds() async throws {
        let profile = ACPAgentProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "/bin/sh")
        let client  = try await ACPProviderRegistry(profiles: [.claudeCode: profile]).client(for: .claudeCode)
        #expect(client is ClaudeSessionClient)
    }
}
#endif
