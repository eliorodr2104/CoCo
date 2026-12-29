#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// How each agent says that nobody is signed in, taken from what the real ones answered.
struct SignedOutTests {

    private func claude(_ account: String) -> (any ProviderClientProtocol, @Sendable () -> [ScriptedACPTransport]) {
        let started = StartedProcesses()
        let client  = ClaudeSessionClient(executable: "/bin/sh") { _, _ in
            let transport = ScriptedACPTransport { message, transport in
                guard message["type"]?.stringValue == "control_request", let id = message["request_id"]?.stringValue else { return }
                let greeting = #"{"account":\#(account),"commands":[{"name":"compact","description":"Shorten","argumentHint":""}]}"#
                await transport.emitRaw(Data(#"{"type":"control_response","response":{"request_id":"\#(id)","subtype":"success","response":\#(greeting)}}"#.utf8))
            }
            started.add(transport)
            return transport
        }
        return (client, { started.all })
    }

    private nonisolated final class StartedProcesses: Sendable {
        private let transports = Mutex<[ScriptedACPTransport]>([])
        var all: [ScriptedACPTransport] { transports.withLock { $0 } }
        func add(_ transport: ScriptedACPTransport) { transports.withLock { $0.append(transport) } }
    }

    @Test("Claude without an account is not asked anything, and its process ends", arguments: [SessionOrigin.new, .resume("old")])
    func claudeIsSignedOut(origin: SessionOrigin) async throws {
        let (client, processes) = claude(#"{"tokenSource":"none","apiProvider":"firstParty"}"#)
        try await client.connect()
        await #expect(throws: ProviderError.signInRequired(.claudeCode)) {
            try await client.openSession(cwd: "/tmp", mcpServers: [], from: origin)
        }
        #expect(processes().count == 1)
        #expect(await processes().first?.didStop() == true)
    }

    @Test("Claude with an API key, a token or another cloud is signed in", arguments: [
        #"{"tokenSource":"none","apiKeySource":"ANTHROPIC_API_KEY","apiProvider":"firstParty"}"#,
        #"{"tokenSource":"ANTHROPIC_AUTH_TOKEN","apiProvider":"firstParty"}"#,
        #"{"apiProvider":"bedrock"}"#,
        #"{"apiProvider":"firstParty","subscriptionType":"max"}"#,
    ])
    func claudeIsSignedIn(account: String) async throws {
        let (client, _) = claude(account)
        try await client.connect()
        let id = try await client.openSession(cwd: "/tmp", mcpServers: [], from: .new).id
        await client.disconnect()
        let offered = await client.updates.first { if case .commandsOffered = $0 { true } else { false } }
        #expect(offered == .commandsOffered(sessionID: id, commands: [AgentCommand(name: "compact", detail: "Shorten")].compactMap(\.self)))
    }

    @Test("A sign-in that ran out in the middle is told the same way, and another error is not", arguments: [true, false])
    func claudeRunsOut(isSignIn: Bool) async throws {
        let (client, processes) = claude(#"{"apiProvider":"firstParty"}"#)
        try await client.connect()
        let id   = try await client.openSession(cwd: "/tmp", mcpServers: [], from: .new).id
        let turn = Task { try await client.prompt(sessionID: id, blocks: [.text("hi")]) }
        let process = try #require(processes().first)
        var message: String?
        while message == nil {
            message = await process.sentMessages().first { $0["type"]?.stringValue == "user" }?["uuid"]?.stringValue
            await Task.yield()
        }
        for line in [
            #"{"type":"command_lifecycle","command_uuid":"\#(message ?? "")","state":"started"}"#,
            #"{"type":"assistant","error":"\#(isSignIn ? "authentication_failed" : "overloaded")","message":{"content":[{"type":"text","text":"401"}]}}"#,
            #"{"type":"command_lifecycle","command_uuid":"\#(message ?? "")","state":"completed"}"#,
            #"{"type":"result","is_error":true,"result":"401","session_id":"\#(id)"}"#,
        ] { await process.emitRaw(Data(line.utf8)) }
        let expected = isSignIn ? ProviderError.signInRequired(.claudeCode) : .rpcError(code: ProviderError.toolFailure, message: "401")
        await #expect(throws: expected) { try await turn.value }
    }

    private func codex(_ account: String, modelProvider: CodexModelProvider? = nil) -> (CodexAppServerClient, ScriptedACPTransport) {
        let transport = ScriptedACPTransport { message, transport in
            guard let id = message["id"]?.intValue, let method = message["method"]?.stringValue else { return }
            let result = method == "account/read" ? account : #"{"thread":{"id":"t"}}"#
            await transport.emitRaw(Data(#"{"id":\#(id),"result":\#(result)}"#.utf8))
        }
        return (CodexAppServerClient(transport: transport, modelProvider: modelProvider), transport)
    }

    @Test("Codex without an account is found out before any thread or turn, so nothing is tried five times")
    func codexIsSignedOut() async throws {
        let (client, transport) = codex(#"{"account":null,"requiresOpenaiAuth":true}"#)
        await #expect(throws: ProviderError.signInRequired(.codex)) { try await client.connect() }
        #expect(await transport.sentMessages().compactMap { $0["method"]?.stringValue } == ["initialize", "initialized", "account/read"])
        #expect(await transport.didStop())
    }

    @Test("Codex with an account, or without need of one, connects", arguments: [
        #"{"account":{"type":"apiKey"},"requiresOpenaiAuth":true}"#,
        #"{"account":null,"requiresOpenaiAuth":false}"#,
    ])
    func codexIsSignedIn(account: String) async throws {
        try await codex(account).0.connect()
    }

    @Test("An account is not asked for when Codex talks to a server of the person's")
    func codexElsewhere() async throws {
        let server = CodexModelProvider(name: "Mine", baseURL: try #require(URL(string: "http://localhost:1/v1")), envKey: nil)
        let (client, transport) = codex(#"{"account":null,"requiresOpenaiAuth":true}"#, modelProvider: server)
        try await client.connect()
        #expect(await transport.sentMessages().contains { $0["method"]?.stringValue == "account/read" } == false)
    }

    @Test("A Codex turn refused for want of a sign-in says so")
    func codexRunsOut() async throws {
        let (client, transport) = codex(#"{"account":{"type":"chatgpt"},"requiresOpenaiAuth":true}"#)
        try await client.connect()
        _ = try await client.openSession(cwd: "/tmp", mcpServers: [], from: .new)
        let turn = Task { try await client.prompt(sessionID: "t", blocks: [.text("hi")]) }
        while await transport.sentMessages().contains(where: { $0["method"]?.stringValue == "turn/start" }) == false { await Task.yield() }
        await transport.emitRaw(Data(#"{"method":"turn/started","params":{"threadId":"t","turn":{"id":"1"}}}"#.utf8))
        await transport.emitRaw(Data(
            #"{"method":"turn/completed","params":{"threadId":"t","turn":{"id":"1","status":"failed","error":{"message":"401","codexErrorInfo":"unauthorized"}}}}"#.utf8
        ))
        await #expect(throws: ProviderError.signInRequired(.codex)) { try await turn.value }
    }

    @Test("An ACP agent is signed out when it refuses with its own code and names ways to sign in", arguments: [
        (#"[{"id":"google"}]"#, -32000, "{}", true),
        ("[]", -32000, #"{"authMethods":[{"id":"google"}]}"#, true),
        ("[]", -32000, "{}", false),
        (#"[{"id":"google"}]"#, -32603, "{}", false),
    ])
    func acpIsSignedOut(methods: String, code: Int, data: String, isSignedOut: Bool) async throws {
        let transport = ScriptedACPTransport { message, transport in
            guard let id = message["id"]?.intValue else { return }
            let answer = message["method"]?.stringValue == "initialize"
                ? #""result":{"protocolVersion":1,"authMethods":\#(methods)}"#
                : #""error":{"code":\#(code),"message":"No","data":\#(data)}"#
            await transport.emitRaw(Data(#"{"jsonrpc":"2.0","id":\#(id),\#(answer)}"#.utf8))
        }
        let client = ACPClient(provider: .antigravity, transport: transport)
        try await client.connect()
        await #expect(throws: isSignedOut ? ProviderError.signInRequired(.antigravity) : .rpcError(code: code, message: "No")) {
            try await client.newSession(cwd: "/tmp", mcpServers: [])
        }
    }
}
#endif
