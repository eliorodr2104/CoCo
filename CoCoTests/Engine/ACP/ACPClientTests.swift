import Foundation
import Testing
@testable import CoCo

struct ACPClientTests {

    @Test("Completes initialize handshake and emits ready connection state")
    func initializeHandshake() async throws {
        let transport = ScriptedACPTransport { message, transport in
            guard message["method"]?.stringValue == "initialize",
                  let id = message["id"] else { return }
            try? await transport.emitJSON(.object([
                "jsonrpc": .string("2.0"),
                "id": id,
                "result": .object([
                    "protocolVersion": .number(Double(ACPProtocolVersion.current)),
                    "agentInfo": .object(["name": .string("FakeAgent")]),
                    "agentCapabilities": .object([
                        "loadSession": .bool(true),
                        "promptCapabilities": .object(["image": .bool(true)]),
                        "mcpCapabilities": .object([
                            "http": .bool(true),
                            "sse": .bool(false),
                        ]),
                    ]),
                ]),
            ]))
        }

        let client = ACPClient(provider: .antigravity, transport: transport)
        try await client.connect()

        let state = await client.connectionState()
        #expect(
            state == .ready(
                agentName: "FakeAgent",
                capabilities: ACPAgentCapabilities(
                    loadSession: true,
                    imageInput: true,
                    supportsMCPHTTP: true,
                    supportsMCPSSE: false
                )
            )
        )

        let sent = await transport.sentMessages()
        #expect(sent.count == 1)
        #expect(sent[0]["method"]?.stringValue == "initialize")
        #expect(sent[0]["params"]?["protocolVersion"]?.intValue == ACPProtocolVersion.current)

        await client.disconnect()
        #expect(await transport.didStop())
    }

    @Test("Rejects unsupported future ACP protocol version and marks connection failed")
    func rejectsUnsupportedProtocolVersion() async throws {
        let transport = ScriptedACPTransport { message, transport in
            guard message["method"]?.stringValue == "initialize",
                  let id = message["id"] else { return }
            try? await transport.emitJSON(.object([
                "jsonrpc": .string("2.0"),
                "id": id,
                "result": .object([
                    "protocolVersion": .number(Double(ACPProtocolVersion.current + 1)),
                ]),
            ]))
        }

        let client = ACPClient(provider: .antigravity, transport: transport)
        let updates = await client.updates
        let collector = Task<[ACPSessionUpdate], Never> {
            var events: [ACPSessionUpdate] = []
            for await event in updates {
                events.append(event)
            }
            return events
        }

        do {
            try await client.connect()
            Issue.record("Expected unsupported protocol version error")
        } catch let error {
            if case .invalidResponse(let detail) = error {
                #expect(detail.contains("Unsupported ACP protocol version"))
            } else {
                Issue.record("Unexpected ACPError: \(error)")
            }
        }

        let events = await collector.value
        let emittedFailed = events.contains { event in
            if case .connectionStateChanged(.antigravity, .failed) = event { true } else { false }
        }
        #expect(emittedFailed)

        let finalState = await client.connectionState()
        if case .failed = finalState {
            // Expected: failure state must not be overwritten by transport close.
        } else {
            Issue.record("Expected failed state after unsupported protocol version, got \(finalState)")
        }
        #expect(await transport.didStop())
    }

    @Test("Filters disabled MCP servers on session/new and streams chunks before single turnCompleted")
    func streamsFragmentedChunksMalformedLineAndSingleCompletion() async throws {
        let transport = ScriptedACPTransport { message, transport in
            guard let method = message["method"]?.stringValue,
                  let id = message["id"] else { return }

            switch method {
            case "initialize":
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "id": id,
                    "result": .object([
                        "protocolVersion": .number(Double(ACPProtocolVersion.current)),
                    ]),
                ]))

            case "session/new":
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "id": id,
                    "result": .object([
                        "sessionId": .string("sess-42"),
                    ]),
                ]))

            case "session/prompt":
                await transport.emitRaw(Data("not valid json {{{".utf8))
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "method": .string("session/update"),
                    "params": .object([
                        "sessionId": .string("sess-42"),
                        "update": .object([
                            "sessionUpdate": .string("agent_message_chunk"),
                            "content": .object(["text": .string("Hello, ")]),
                        ]),
                    ]),
                ]))
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "method": .string("session/update"),
                    "params": .object([
                        "sessionId": .string("sess-42"),
                        "update": .object([
                            "sessionUpdate": .string("agent_message_chunk"),
                            "content": .object(["text": .string("world!")]),
                        ]),
                    ]),
                ]))
                // Final chunk immediately followed by completion response.
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "id": id,
                    "result": .object([
                        "stopReason": .string("end_turn"),
                    ]),
                ]))

            default:
                break
            }
        }

        let client = ACPClient(provider: .antigravity, transport: transport)
        let updates = await client.updates
        let collector = Task<[ACPSessionUpdate], Never> {
            var events: [ACPSessionUpdate] = []
            for await event in updates {
                events.append(event)
            }
            return events
        }

        try await client.connect()
        let enabledServer = MCPServerConfig(
            name: "Enabled",
            transport: .stdio(command: "mcp-server", args: ["--flag"], env: ["A": "1"]),
            isEnabled: true
        )
        let disabledServer = MCPServerConfig(
            name: "Disabled",
            transport: .stdio(command: "skip-me", args: [], env: [:]),
            isEnabled: false
        )

        let sessionID = try await client.newSession(
            cwd: "/tmp/project",
            mcpServers: [enabledServer, disabledServer]
        )
        #expect(sessionID == "sess-42")

        let stopReason = try await client.prompt(
            sessionID: sessionID,
            blocks: [.text("Say hello")]
        )
        #expect(stopReason == "end_turn")

        await client.disconnect()
        let events = await collector.value

        let assistantText = events.compactMap { event -> String? in
            if case .agentMessageChunk("sess-42", let text) = event { text } else { nil }
        }.joined()
        #expect(assistantText == "Hello, world!")

        let completions = events.filter { event in
            if case .turnCompleted("sess-42", "end_turn") = event { true } else { false }
        }
        #expect(completions.count == 1)

        // Ensure turnCompleted came after the final message chunk.
        let lastChunkIndex = events.lastIndex {
            if case .agentMessageChunk = $0 { true } else { false }
        }
        let completionIndex = events.firstIndex {
            if case .turnCompleted = $0 { true } else { false }
        }
        #expect(lastChunkIndex != nil && completionIndex != nil && lastChunkIndex! < completionIndex!)

        // Verify disabled MCP server was excluded from session/new.
        let sent = await transport.sentMessages()
        let newSessionMessage = sent.first { $0["method"]?.stringValue == "session/new" }
        let mcpArray = newSessionMessage?["params"]?["mcpServers"]?.arrayValue ?? []
        #expect(mcpArray.count == 1)
        #expect(mcpArray[0]["name"]?.stringValue == "Enabled")
    }

    @Test("Permission cancellation sends cancelled outcome and unsupported method returns -32601")
    func permissionCancellationAndUnsupportedMethod() async throws {
        let handler = RecordingPermissionHandler { _ in nil }
        let transport = ScriptedACPTransport { message, transport in
            guard message["method"]?.stringValue == "initialize",
                  let id = message["id"] else { return }
            try? await transport.emitJSON(.object([
                "jsonrpc": .string("2.0"),
                "id": id,
                "result": .object([
                    "protocolVersion": .number(Double(ACPProtocolVersion.current)),
                ]),
            ]))
        }

        let client = ACPClient(
            provider: .antigravity,
            transport: transport,
            permissionHandler: handler
        )
        try await client.connect()

        // Emit agent-initiated permission request (id: 99).
        try await transport.emitJSON(.object([
            "jsonrpc": .string("2.0"),
            "id": .number(99),
            "method": .string("session/request_permission"),
            "params": .object([
                "sessionId": .string("sess-1"),
                "toolCall": .object([
                    "toolCallId": .string("tc-1"),
                    "title": .string("Delete file"),
                    "kind": .string("delete"),
                ]),
                "options": .array([
                    .object([
                        "optionId": .string("allow-1"),
                        "name": .string("Allow"),
                        "kind": .string("allow_once"),
                    ]),
                ]),
            ]),
        ]))

        // Emit unsupported agent-initiated method (id: 100).
        try await transport.emitJSON(.object([
            "jsonrpc": .string("2.0"),
            "id": .number(100),
            "method": .string("fs/read_text_file"),
            "params": .object([:]),
        ]))

        // Wait deterministically for initialize + permission reply + unsupported error reply.
        await transport.waitForSentCount(3)

        let sent = await transport.sentMessages()
        let permissionReply = sent.first { $0["id"]?.intValue == 99 }
        #expect(permissionReply?["result"]?["outcome"]?["outcome"]?.stringValue == "cancelled")

        let unsupportedReply = sent.first { $0["id"]?.intValue == 100 }
        #expect(unsupportedReply?["error"]?["code"]?.intValue == -32601)

        let recorded = await handler.requests()
        #expect(recorded.count == 1)
        #expect(recorded[0].requestID == 99)

        await client.disconnect()
    }

    @Test("EOF during pending request fails with processNotRunning and finishes updates")
    func eofFailsPendingRequest() async throws {
        let transport = ScriptedACPTransport { message, transport in
            guard let method = message["method"]?.stringValue,
                  let id = message["id"] else { return }
            if method == "initialize" {
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "id": id,
                    "result": .object([
                        "protocolVersion": .number(Double(ACPProtocolVersion.current)),
                    ]),
                ]))
            } else if method == "session/new" {
                await transport.closeIncoming()
            }
        }

        let client = ACPClient(provider: .antigravity, transport: transport)
        let updates = await client.updates
        let collector = Task<[ACPSessionUpdate], Never> {
            var events: [ACPSessionUpdate] = []
            for await event in updates {
                events.append(event)
            }
            return events
        }

        try await client.connect()
        do {
            _ = try await client.newSession(cwd: "/tmp", mcpServers: [])
            Issue.record("Expected processNotRunning on EOF")
        } catch let error {
            #expect(error == .processNotRunning)
        }

        let events = await collector.value
        #expect(await client.connectionState() == .disconnected)
        #expect(events.contains(.connectionStateChanged(provider: .antigravity, state: .disconnected)))
    }

    @Test("Propagates JSON-RPC error responses from agent")
    func propagatesRPCError() async throws {
        let transport = ScriptedACPTransport { message, transport in
            guard let method = message["method"]?.stringValue,
                  let id = message["id"] else { return }
            if method == "initialize" {
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "id": id,
                    "result": .object([
                        "protocolVersion": .number(Double(ACPProtocolVersion.current)),
                    ]),
                ]))
            } else if method == "session/new" {
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "id": id,
                    "error": .object([
                        "code": .number(-32000),
                        "message": .string("Auth required"),
                    ]),
                ]))
            }
        }

        let client = ACPClient(provider: .antigravity, transport: transport)
        try await client.connect()

        do {
            _ = try await client.newSession(cwd: "/tmp", mcpServers: [])
            Issue.record("Expected rpcError")
        } catch let error {
            #expect(error == .rpcError(code: -32000, message: "Auth required"))
        }

        await client.disconnect()
    }

    @Test("What an agent said of its context in one turn is not repeated for the next")
    func usageBelongsToItsTurn() async throws {
        let transport = ScriptedACPTransport { message, transport in
            guard let method = message["method"]?.stringValue,
                  let id = message["id"] else { return }

            let isFirst = message["params"]?["prompt"]?.arrayValue?.first?["text"]?.stringValue == "first"
            if isFirst {
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "method": .string("session/update"),
                    "params": .object([
                        "sessionId": .string("s"),
                        "update": .object([
                            "sessionUpdate": .string("usage_update"),
                            "used": .number(48_200),
                            "size": .number(200_000),
                        ]),
                    ]),
                ]))
            }
            try? await transport.emitJSON(.object([
                "jsonrpc": .string("2.0"),
                "id": id,
                "result": method == "initialize"
                    ? .object(["protocolVersion": .number(Double(ACPProtocolVersion.current))])
                    : .object(["stopReason": .string("end_turn")]),
            ]))
        }
        let client = ACPClient(provider: .antigravity, transport: transport)
        try await client.connect()

        try await client.prompt(sessionID: "s", blocks: [.text("first")])
        #expect(await client.lastTurnUsage(for: "s")?.contextTokens == 48_200)
        try await client.prompt(sessionID: "s", blocks: [.text("second")])
        #expect(await client.lastTurnUsage(for: "s") == nil)

        await client.disconnect()
    }
}
