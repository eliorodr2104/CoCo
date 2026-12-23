#if os(macOS)
import Foundation
import Testing
@testable import CoCo

struct NativeSessionContinuityTests {

    private func makeStubScript(outputLines: [String]) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-cli-stub-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let scriptURL = dir.appendingPathComponent("stub-cli.sh")
        let body = """
        #!/bin/sh
        cat <<'EOF'
        \(outputLines.joined(separator: "\n"))
        EOF
        """
        try Data(body.utf8).write(to: scriptURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        return scriptURL
    }

    @Test("ACPAgentCapabilities defaults resumeSession and forkSession to false and backward-decodes legacy JSON")
    func capabilitiesBackwardDecoding() throws {
        let defaults = ACPAgentCapabilities()
        #expect(defaults.loadSession == false)
        #expect(defaults.resumeSession == false)
        #expect(defaults.forkSession == false)

        let legacyJSON = #"{"loadSession":true,"imageInput":true,"supportsMCPHTTP":false,"supportsMCPSSE":true}"#
        let decoded = try JSONDecoder().decode(ACPAgentCapabilities.self, from: Data(legacyJSON.utf8))
        #expect(decoded.loadSession == true)
        #expect(decoded.resumeSession == false)
        #expect(decoded.forkSession == false)
        #expect(decoded.imageInput == true)
        #expect(decoded.supportsMCPSSE == true)

        let jsonWithResume = JSONValue.object([
            "loadSession": .bool(false),
            "sessionCapabilities": .object([
                "resume": .object([:]),
                "fork": .bool(true),
            ]),
        ])
        let parsed = ACPAgentCapabilities(json: jsonWithResume)
        #expect(parsed.loadSession == false)
        #expect(parsed.resumeSession == true)
        #expect(parsed.forkSession == true)
    }

    @Test("ClaudeCLIClient advertises loadSession=false and exposes remoteSessionID only after stream emits session_id")
    func claudeCLISessionContinuity() async throws {
        let stubURL = try makeStubScript(outputLines: [
            #"{"type":"assistant","session_id":"claude-real-123","message":{"content":[{"type":"text","text":"Hi"}]}}"#,
            #"{"type":"result","session_id":"claude-real-123","stop_reason":"end_turn","is_error":false}"#,
        ])
        defer { try? FileManager.default.removeItem(at: stubURL.deletingLastPathComponent()) }

        let client = ClaudeCLIClient(
            profile: ACPAgentProfile(
                provider  : .claudeCode,
                bridge    : .claudeCLI,
                executable: stubURL.path
            )
        )
        try await client.connect()

        let state = await client.connectionState()
        guard case .ready(_, let capabilities) = state else {
            Issue.record("Expected ready state, got \(state)")
            return
        }
        #expect(capabilities.loadSession == false)
        #expect(capabilities.resumeSession == true)
        #expect(capabilities.forkSession == false)

        let localSessionID = try await client.newSession(
            cwd       : stubURL.deletingLastPathComponent().path,
            mcpServers: []
        )
        #expect(await client.remoteSessionID(for: localSessionID) == nil)

        _ = try await client.prompt(sessionID: localSessionID, blocks: [.text("hello")])
        #expect(await client.remoteSessionID(for: localSessionID) == "claude-real-123")
        #expect(await client.remoteSessionID(for: localSessionID) != localSessionID)

        await client.disconnect()
        #expect(await client.remoteSessionID(for: localSessionID) == nil)
    }

    @Test("CodexCLIClient advertises loadSession=false and exposes remoteSessionID only after thread.started")
    func codexCLISessionContinuity() async throws {
        let stubURL = try makeStubScript(outputLines: [
            #"{"type":"thread.started","thread_id":"codex-thread-456"}"#,
            #"{"type":"item.completed","item":{"id":"m1","type":"agent_message","text":"Done"}}"#,
        ])
        defer { try? FileManager.default.removeItem(at: stubURL.deletingLastPathComponent()) }

        let client = CodexCLIClient(
            profile: ACPAgentProfile(
                provider  : .codex,
                bridge    : .codexCLI,
                executable: stubURL.path
            )
        )
        try await client.connect()

        let state = await client.connectionState()
        guard case .ready(_, let capabilities) = state else {
            Issue.record("Expected ready state, got \(state)")
            return
        }
        #expect(capabilities.loadSession == false)
        #expect(capabilities.resumeSession == true)
        #expect(capabilities.forkSession == false)

        let localSessionID = try await client.newSession(
            cwd       : stubURL.deletingLastPathComponent().path,
            mcpServers: []
        )
        #expect(await client.remoteSessionID(for: localSessionID) == nil)

        _ = try await client.prompt(sessionID: localSessionID, blocks: [.text("hello")])
        #expect(await client.remoteSessionID(for: localSessionID) == "codex-thread-456")
        #expect(await client.remoteSessionID(for: localSessionID) != localSessionID)

        await client.disconnect()
        #expect(await client.remoteSessionID(for: localSessionID) == nil)
    }

    @Test("ACPClient returns remoteSessionID for established server sessions and clears it on disconnect")
    func acpClientRemoteSessionID() async throws {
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
                    "result": .object([
                        "sessionId": .string("acp-remote-789"),
                    ]),
                ]))
            }
        }

        let client = ACPClient(provider: .antigravity, transport: transport)
        try await client.connect()
        #expect(await client.remoteSessionID(for: "unknown") == nil)

        let sessionID = try await client.newSession(cwd: "/tmp", mcpServers: [])
        #expect(await client.remoteSessionID(for: sessionID) == "acp-remote-789")

        await client.disconnect()
        #expect(await client.remoteSessionID(for: sessionID) == nil)
    }

    @Test("Both CLIs report one turn's usage, and Codex keeps counting from the thread's last total")
    func cliTurnUsage() async throws {
        let claudeStub = try makeStubScript(outputLines: [
            #"{"type":"rate_limit_event","rate_limit_info":{"unifiedWindows":{"five_hour":{"utilization":0.11}}}}"#,
            #"{"type":"result","session_id":"c","is_error":false,"usage":{"input_tokens":2,"output_tokens":4},"modelUsage":{"claude-haiku-5-5":{"inputTokens":1211}}}"#,
        ])
        defer { try? FileManager.default.removeItem(at: claudeStub.deletingLastPathComponent()) }
        let claude = ClaudeCLIClient(
            profile: ACPAgentProfile(provider: .claudeCode, bridge: .claudeCLI, executable: claudeStub.path)
        )
        try await claude.connect()
        let claudeSession = try await claude.newSession(cwd: claudeStub.deletingLastPathComponent().path, mcpServers: [])
        #expect(await claude.lastTurnUsage(for: claudeSession) == nil)
        for _ in 1...2 {
            _ = try await claude.prompt(sessionID: claudeSession, blocks: [.text("hello")])
            let usage = await claude.lastTurnUsage(for: claudeSession)
            #expect(usage?.outputTokens == 4)
            #expect(usage?.limits?.windows.first?.used == 0.11)
        }

        // The totals grow with every run, as they do on a real thread.
        let codexStub = try makeStubScript(outputLines: [])
        defer { try? FileManager.default.removeItem(at: codexStub.deletingLastPathComponent()) }
        try Data("""
        #!/bin/sh
        echo x >> runs
        n=$(($(wc -l < runs)))
        echo '{"type":"thread.started","thread_id":"t"}'
        echo "{\\"type\\":\\"turn.completed\\",\\"usage\\":{\\"input_tokens\\":$((n * 100)),\\"output_tokens\\":$((n * 7))}}"
        """.utf8).write(to: codexStub)
        let codex = CodexCLIClient(
            profile: ACPAgentProfile(provider: .codex, bridge: .codexCLI, executable: codexStub.path)
        )
        try await codex.connect()
        let codexSession = try await codex.newSession(cwd: codexStub.deletingLastPathComponent().path, mcpServers: [])
        for _ in 1...3 {
            _ = try await codex.prompt(sessionID: codexSession, blocks: [.text("hello")])
            let usage = await codex.lastTurnUsage(for: codexSession)
            #expect(usage?.inputTokens == 100)
            #expect(usage?.cachedTokens == nil)
            #expect(usage?.outputTokens == 7)
        }
    }
}
#endif
