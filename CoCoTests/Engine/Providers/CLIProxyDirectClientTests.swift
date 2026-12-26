#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

struct CLIProxyDirectClientTests {

    private func makeAccount(
        _ id    : String,
        endpoint: String,
        keyRef  : String? = nil,
        enabled : Bool = true
    ) throws -> CLIProxyDirectLaunchConfig.Account {
        let parsed = try CLIProxyEndpoint(endpoint)
        return CLIProxyDirectLaunchConfig.Account(
            id           : id,
            label        : id,
            baseURLString: parsed.baseURL.absoluteString,
            keyRef       : keyRef,
            isEnabled    : enabled
        )
    }

    private func makeClient(
        accounts        : [CLIProxyDirectLaunchConfig.Account],
        strategy        : CLIProxyRoutingStrategy = .sessionAffinity,
        fixedAccountID  : String? = nil,
        prefersStreaming: Bool = true,
        maxRetries      : Int = 1,
        timeout         : TimeInterval = 5,
        secret          : @escaping @Sendable (String) -> String? = { _ in "sk-test-secret-999" },
        diagnostics     : ProviderDiagnosticsStore = ProviderDiagnosticsStore(),
        onTransition    : (@Sendable () async -> Void)? = nil
    ) -> CLIProxyDirectClient {
        let config = CLIProxyDirectLaunchConfig(
            accounts             : accounts,
            routingStrategy      : strategy,
            fixedAccountID       : fixedAccountID,
            prefersStreaming     : prefersStreaming,
            requestTimeoutSeconds: timeout,
            maxRetryAttempts     : maxRetries
        )
        return CLIProxyDirectClient(
            provider                : .cliProxy,
            config                  : config,
            client                  : StubServer.client(timeout: timeout),
            retryPolicy             : CLIProxyRetryPolicy(maxRetries: maxRetries, baseDelay: .milliseconds(1), maxDelay: .seconds(2), sleep: { _ in }),
            diagnostics             : diagnostics,
            secret                  : secret,
            onAccountStateTransition: onTransition
        )
    }

    private func openConfiguredSession(
        on client: CLIProxyDirectClient,
        model    : String = "gpt-4.1"
    ) async throws -> String {
        try await client.connect()
        let sessionID = try await client.newSession(cwd: "/tmp", mcpServers: [])
        try await client.configureSession(
            sessionID: sessionID,
            selection: ModelSelection(provider: .cliProxy, model: model)
        )
        return sessionID
    }

    private func collectTurn(
        client   : CLIProxyDirectClient,
        sessionID: String,
        prompt   : String
    ) async throws -> (text: String, thoughts: String, completed: Bool, usage: TurnUsage?, stopReason: String?) {
        let collector = Task { () -> (String, String, Bool, String?) in
            var text = ""
            var thoughts = ""
            for await update in client.updates {
                switch update {
                case .agentMessageChunk(let sid, let chunk) where sid == sessionID:
                    text.append(chunk)
                case .agentThoughtChunk(let sid, let chunk) where sid == sessionID:
                    thoughts.append(chunk)
                case .turnCompleted(let sid, let reason) where sid == sessionID:
                    return (text, thoughts, true, reason)
                default:
                    break
                }
            }
            return (text, thoughts, false, nil)
        }
        try await client.prompt(sessionID: sessionID, blocks: [.text(prompt)])
        let collected = await collector.value
        let usage = await client.lastTurnUsage(for: sessionID)
        return (collected.0, collected.1, collected.2, usage, collected.3)
    }

    @Test("SSE parser handles split UTF-8 characters, reasoning deltas, CRLF, BOM, comments, and usage")
    func sseParserEdgeCases() {
        var parser = CLIProxySSEParser()
        let full = "\u{FEFF}: keep-alive\r\ndata: {\"choices\":[{\"delta\":{\"reasoning_content\":\"think\"}}]}\r\ndata: {\"choices\":[{\"delta\":{\"content\":\"héllo 🚀\"}}]}\r\ndata: {\"model\":\"gpt-4.1\",\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":100,\"prompt_tokens_details\":{\"cached_tokens\":40},\"completion_tokens\":25}}\r\ndata: [DONE]\r\n"
        let bytes = Array(full.utf8)
        var events: [CLIProxySSEParser.Event] = []
        // Feed 1 byte at a time to split multi-byte UTF-8 sequences across chunk boundaries.
        for byte in bytes {
            events.append(contentsOf: parser.push(Data([byte])))
        }
        events.append(contentsOf: parser.finish())

        #expect(events.contains(.thoughtDelta("think")))
        #expect(events.contains(.contentDelta("héllo 🚀")))
        #expect(events.contains(.finishReason("stop")))
        #expect(events.contains(.done))
        if let usageEvent = events.first(where: { if case .usage = $0 { return true }; return false }),
           case .usage(let usage) = usageEvent {
            #expect(usage.inputTokens == 60)
            #expect(usage.cachedTokens == 40)
            #expect(usage.outputTokens == 25)
            #expect(usage.model == "gpt-4.1")
        } else {
            Issue.record("Expected usage event")
        }
    }

    @Test("Streaming request emits reasoning, text, usage, and session affinity headers")
    func streamingSuccess() async throws {
        let server = StubServer { _ in
            let chunks = [
                Data("data: {\"choices\":[{\"delta\":{\"reasoning\":\"step 1\"}}]}\n\n".utf8),
                Data("data: {\"choices\":[{\"delta\":{\"content\":\"Hello \"}}]}\n\n".utf8),
                Data("data: {\"choices\":[{\"delta\":{\"content\":\"world\"}}]}\n\n".utf8),
                Data("data: {\"model\":\"gpt-5\",\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":20,\"completion_tokens\":5}}\n\n".utf8),
                Data("data: [DONE]\n\n".utf8),
            ]
            return .stream(headers: ["Content-Type": "text/event-stream"], chunks: chunks)
        }
        let client = makeClient(accounts: [try makeAccount("primary", endpoint: server.address, keyRef: "ref-1")])
        let sessionID = try await openConfiguredSession(on: client, model: "gpt-5")
        let result = try await collectTurn(client: client, sessionID: sessionID, prompt: "hi")

        #expect(result.thoughts == "step 1")
        #expect(result.text == "Hello world")
        #expect(result.completed)
        #expect(result.stopReason == "end_turn")
        #expect(result.usage?.inputTokens == 20)
        #expect(result.usage?.outputTokens == 5)

        let req = try #require(server.requests.first { $0.url?.path == "/v1/chat/completions" })
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test-secret-999")
        #expect(req.value(forHTTPHeaderField: "X-Session-ID") == sessionID)
        #expect(req.value(forHTTPHeaderField: "X-Session-Affinity") == sessionID)
        await client.disconnect()
    }

    @Test("Non-streaming request parses assistant text, reasoning, and usage")
    func nonStreamingSuccess() async throws {
        let server = StubServer { _ in
            let payload = """
            {"id":"c1","model":"claude-sonnet-4","choices":[{"index":0,"message":{"role":"assistant","content":"Done.","reasoning_content":"Checked."},"finish_reason":"stop"}],"usage":{"prompt_tokens":15,"completion_tokens":4}}
            """
            return .answer(headers: ["Content-Type": "application/json"], body: Data(payload.utf8))
        }
        let client = makeClient(
            accounts        : [try makeAccount("primary", endpoint: server.address, keyRef: "ref-1")],
            prefersStreaming: false
        )
        let sessionID = try await openConfiguredSession(on: client, model: "claude-sonnet-4")
        let result = try await collectTurn(client: client, sessionID: sessionID, prompt: "check")

        #expect(result.thoughts == "Checked.")
        #expect(result.text == "Done.")
        #expect(result.completed)
        #expect(result.usage?.inputTokens == 15)
        #expect(result.usage?.outputTokens == 4)
        await client.disconnect()
    }

    @Test("Quota exhaustion fails over to secondary account and triggers transition callback")
    func quotaExhaustionFailover() async throws {
        let transitioned = Mutex(false)
        let badServer = StubServer { _ in
            .answer(
                status: 429,
                headers: ["Content-Type": "application/json"],
                body: Data(#"{"error":{"code":"insufficient_quota","message":"quota exceeded","reset_seconds":600}}"#.utf8)
            )
        }
        let goodServer = StubServer { _ in
            .answer(
                headers: ["Content-Type": "application/json"],
                body: Data(#"{"model":"gpt-4.1","choices":[{"message":{"role":"assistant","content":"from backup"},"finish_reason":"stop"}]}"#.utf8)
            )
        }
        let client = makeClient(
            accounts: [
                try makeAccount("acct-1", endpoint: badServer.address, keyRef: "ref-1"),
                try makeAccount("acct-2", endpoint: goodServer.address, keyRef: "ref-2"),
            ],
            strategy: .firstAvailable,
            prefersStreaming: false,
            maxRetries: 0,
            onTransition: { transitioned.withLock { $0 = true } }
        )
        let sessionID = try await openConfiguredSession(on: client)
        let result = try await collectTurn(client: client, sessionID: sessionID, prompt: "hello")

        #expect(result.text == "from backup")
        #expect(result.completed)
        #expect(badServer.requests.filter { $0.url?.path == "/v1/chat/completions" }.count == 1)
        #expect(goodServer.requests.filter { $0.url?.path == "/v1/chat/completions" }.count == 1)
        #expect(transitioned.withLock { $0 })
        await client.disconnect()
    }

    @Test("Transient rate limit retries with bounded backoff before succeeding")
    func rateLimitRetry() async throws {
        let attempts = Mutex(0)
        let server = StubServer { request in
            if request.url?.path == "/v1/models" {
                return .answer(body: StubServer.list(["gpt-4.1"]))
            }
            let current = attempts.withLock { value in
                value += 1
                return value
            }
            if current == 1 {
                return .answer(
                    status: 429,
                    headers: ["Retry-After": "1", "Content-Type": "application/json"],
                    body: Data(#"{"error":{"type":"rate_limit_error","message":"slow down"}}"#.utf8)
                )
            }
            return .answer(
                headers: ["Content-Type": "application/json"],
                body: Data(#"{"model":"gpt-4.1","choices":[{"message":{"role":"assistant","content":"ok after retry"},"finish_reason":"stop"}]}"#.utf8)
            )
        }
        let client = makeClient(
            accounts        : [try makeAccount("primary", endpoint: server.address, keyRef: "ref-1")],
            prefersStreaming: false,
            maxRetries      : 2
        )
        let sessionID = try await openConfiguredSession(on: client)
        let result = try await collectTurn(client: client, sessionID: sessionID, prompt: "go")

        #expect(result.text == "ok after retry")
        #expect(attempts.withLock { $0 } == 2)
        await client.disconnect()
    }

    @Test("Stream failure after partial output is NEVER retried or failed over")
    func noDuplicateRetryAfterOutput() async throws {
        let serverA = StubServer { _ in
            .stream(
                headers: ["Content-Type": "text/event-stream"],
                chunks: [
                    Data("data: {\"choices\":[{\"delta\":{\"content\":\"partial \"}}]}\n\n".utf8),
                    Data("data: {\"error\":{\"code\":\"server_error\",\"message\":\"dropped\"}}\n\n".utf8),
                ]
            )
        }
        let serverB = StubServer { _ in
            .answer(body: Data(#"{"choices":[{"message":{"content":"should-not-run"}}]}"#.utf8))
        }
        let client = makeClient(
            accounts: [
                try makeAccount("acct-1", endpoint: serverA.address, keyRef: "ref-1"),
                try makeAccount("acct-2", endpoint: serverB.address, keyRef: "ref-2"),
            ],
            strategy: .firstAvailable,
            prefersStreaming: true,
            maxRetries: 2
        )
        let sessionID = try await openConfiguredSession(on: client)
        let thrown = await #expect(throws: ProviderError.self) {
            try await client.prompt(sessionID: sessionID, blocks: [.text("go")])
        }
        #expect(thrown != nil)
        let chatA = serverA.requests.filter { $0.url?.path == "/v1/chat/completions" }
        let chatB = serverB.requests.filter { $0.url?.path == "/v1/chat/completions" }
        #expect(chatA.count == 1)
        #expect(chatB.isEmpty)
        await client.disconnect()
    }

    @Test("Malformed non-streaming JSON throws invalidResponse error")
    func malformedResponse() async throws {
        let server = StubServer(.answer(status: 200, headers: ["Content-Type": "application/json"], body: Data("{not-json".utf8)))
        let client = makeClient(
            accounts        : [try makeAccount("primary", endpoint: server.address, keyRef: "ref-1")],
            prefersStreaming: false,
            maxRetries      : 0
        )
        let sessionID = try await openConfiguredSession(on: client)
        await #expect(throws: ProviderError.self) {
            try await client.prompt(sessionID: sessionID, blocks: [.text("go")])
        }
        await client.disconnect()
    }

    @Test("Diagnostics and errors never leak API keys")
    func secretRedaction() async throws {
        let secretToken = "sk-super-secret-value-xyz"
        let diagnostics = ProviderDiagnosticsStore()
        let server = StubServer(.answer(status: 401, body: Data("unauthorized for \(secretToken)".utf8)))
        let client = makeClient(
            accounts        : [try makeAccount("primary", endpoint: server.address, keyRef: "ref-1")],
            prefersStreaming: false,
            maxRetries      : 0,
            secret          : { _ in secretToken },
            diagnostics     : diagnostics
        )
        let sessionID = try await openConfiguredSession(on: client)
        let error = await #expect(throws: ProviderError.self) {
            try await client.prompt(sessionID: sessionID, blocks: [.text("secret prompt \(secretToken)")])
        }
        let message = error?.localizedDescription ?? ""
        #expect(!message.contains(secretToken))

        let events = await diagnostics.snapshot(for: .cliProxy)
        let report = await diagnostics.sanitizedReport(for: .cliProxy)
        #expect(!events.isEmpty)
        #expect(!report.contains(secretToken))
        for event in events {
            #expect(!event.outcome.contains(secretToken))
            #expect(!event.kind.contains(secretToken))
        }
        await client.disconnect()
    }

    @Test("Health check measures /healthz and /v1/models and reports degraded state on failure")
    func healthCheck() async throws {
        let server = StubServer { request in
            if request.url?.path == "/healthz" {
                return .answer(status: 200, body: Data("ok".utf8))
            }
            return .answer(body: StubServer.list(["gpt-4.1", "claude-sonnet-4"]))
        }
        let endpoint = try CLIProxyEndpoint(server.address)
        let report = await StubServer.client().healthCheck(at: endpoint, key: "sk-health")
        #expect(report.isHealthy)
        #expect(report.healthzReachable)
        #expect(report.modelsCount == 2)
        #expect(report.errorMessage == nil)

        let broken = StubServer(.answer(status: 500))
        let brokenReport = await StubServer.client().healthCheck(at: try CLIProxyEndpoint(broken.address), key: nil)
        #expect(!brokenReport.isHealthy)
        #expect(!brokenReport.healthzReachable)
        #expect(brokenReport.modelsCount == nil)
        #expect(brokenReport.errorMessage != nil)
    }

    @Test("Timeout maps cleanly without hanging")
    func timeoutHandling() async throws {
        let server = StubServer(.failure(.timedOut))
        let client = makeClient(
            accounts        : [try makeAccount("primary", endpoint: server.address, keyRef: "ref-1")],
            prefersStreaming: false,
            maxRetries      : 0,
            timeout         : 1
        )
        let sessionID = try await openConfiguredSession(on: client)
        let error = await #expect(throws: ProviderError.self) {
            try await client.prompt(sessionID: sessionID, blocks: [.text("hi")])
        }
        #expect(error != nil)
        await client.disconnect()
    }

    @Test("Cancel ends an active turn cleanly and emits cancelled stop reason")
    func cancellation() async throws {
        let server = StubServer { request in
            if request.url?.path == "/v1/models" {
                return .answer(body: StubServer.list(["gpt-4.1"]))
            }
            return .silence
        }
        let client = makeClient(
            accounts        : [try makeAccount("primary", endpoint: server.address, keyRef: "ref-1")],
            prefersStreaming: true,
            maxRetries      : 0,
            timeout         : 5
        )
        let sessionID = try await openConfiguredSession(on: client)
        let promptTask = Task { () -> String? in
            try? await client.prompt(sessionID: sessionID, blocks: [.text("wait")])
        }
        try await Task.sleep(for: .milliseconds(30))
        try await client.cancel(sessionID: sessionID)
        let stopReason = await promptTask.value
        #expect(stopReason == "cancelled")
        await client.disconnect()
    }

    @Test("Connect populates sessionOptions.availableModels and empty model resolves to the first discovered model")
    func connectPopulatesModelsAndResolvesDefault() async throws {
        let requestedBody = Mutex<Data?>(nil)
        let server = StubServer { request in
            if request.url?.path == "/v1/models" {
                return .answer(body: StubServer.list(["gpt-alpha", "gpt-beta"]))
            }
            requestedBody.withLock { $0 = StubServer.body(of: request) }
            let payload = """
            {"id":"c1","model":"gpt-alpha","choices":[{"index":0,"message":{"role":"assistant","content":"OK"},"finish_reason":"stop"}]}
            """
            return .answer(headers: ["Content-Type": "application/json"], body: Data(payload.utf8))
        }
        let client = makeClient(
            accounts        : [try makeAccount("primary", endpoint: server.address, keyRef: "ref-1")],
            prefersStreaming: false
        )
        try await client.connect()
        let sessionID = try await client.newSession(cwd: "/tmp", mcpServers: [])
        let options = await client.sessionOptions(sessionID: sessionID)
        #expect(options.availableModels.map(\.id) == ["gpt-alpha", "gpt-beta"])

        try await client.configureSession(
            sessionID: sessionID,
            selection: ModelSelection(provider: .cliProxy, model: "")
        )
        let stopReason = try await client.prompt(sessionID: sessionID, blocks: [.text("ping")])
        #expect(stopReason == "end_turn")
        let bodyData = try #require(requestedBody.withLock { $0 })
        let decoded = try JSONDecoder().decode(JSONValue.self, from: bodyData)
        #expect(decoded["model"]?.stringValue == "gpt-alpha")
        // The server never said which levels it knows.
        #expect(decoded["reasoning_effort"] == nil)
        await client.disconnect()
    }

    private nonisolated static func delta(_ text: String) -> Data {
        Data("data: {\"choices\":[{\"delta\":{\"content\":\"\(text)\"}}]}\n\n".utf8)
    }

    /// The messages of the last chat request `server` got.
    private func messages(sentTo server: StubServer) throws -> [JSONValue] {
        let request = try #require(server.requests.last { $0.url?.path == "/v1/chat/completions" })
        let body    = try #require(StubServer.body(of: request))
        return try JSONDecoder().decode(JSONValue.self, from: body)["messages"]?.arrayValue ?? []
    }

    @Test("An answer that stops without an end, or is no stream at all, is a failure and not an empty answer", arguments: [
        Data("<html>Sign in</html>".utf8),
        Data(),
        CLIProxyDirectClientTests.delta("cut sho"),
    ])
    func truncatedStream(body: Data) async throws {
        let server    = StubServer { _ in .stream(chunks: [body]) }
        let client    = makeClient(accounts: [try makeAccount("primary", endpoint: server.address)], maxRetries: 0)
        let sessionID = try await openConfiguredSession(on: client)
        await #expect(throws: ProviderError.self) {
            try await client.prompt(sessionID: sessionID, blocks: [.text("go")])
        }
        await client.disconnect()
    }

    @Test("A line without an end is cut off")
    func endlessLine() async throws {
        let line     = Data(repeating: UInt8(ascii: "a"), count: CLIProxyClient.maximumAnswerSize + 4096)
        let server   = StubServer { _ in .stream(chunks: [line]) }
        let endpoint = try CLIProxyEndpoint(server.address)
        await #expect(throws: CLIProxyError.tooLarge) {
            try await StubServer.client().streamChat(
                CLIProxyClient.ChatRequest(model: "m", messages: [], stream: true),
                at : endpoint,
                key: nil
            ) { _ in }
        }
    }

    @Test("The next message carries what the chat shows of an answer cut short, but no message that got none")
    func historyAfterFailure() async throws {
        let server    = StubServer { _ in .stream(chunks: [Self.delta("half")]) }
        let client    = makeClient(accounts: [try makeAccount("primary", endpoint: server.address)], maxRetries: 0)
        let sessionID = try await openConfiguredSession(on: client)
        _ = try? await client.prompt(sessionID: sessionID, blocks: [.text("one")])

        server.reply(.answer(status: 500))
        _ = try? await client.prompt(sessionID: sessionID, blocks: [.text("two")])

        server.reply(.stream(chunks: [Self.delta("ok"), Data("data: [DONE]\n\n".utf8)]))
        try await client.prompt(sessionID: sessionID, blocks: [.text("three")])
        #expect(try messages(sentTo: server).compactMap { $0["content"]?.stringValue } == ["one", "half", "three"])
        await client.disconnect()
    }

    @Test("A saved key that cannot be read stops the message: it is not sent without one")
    func unreadableKey() async throws {
        let server    = StubServer(models: ["gpt-4.1"])
        let client    = makeClient(accounts: [try makeAccount("primary", endpoint: server.address, keyRef: "ref-1")], secret: { _ in nil })
        let sessionID = try await openConfiguredSession(on: client)
        await #expect(throws: ProviderError.signInRequired(.cliProxy)) {
            try await client.prompt(sessionID: sessionID, blocks: [.text("go")])
        }
        #expect(!server.requests.contains { $0.url?.path == "/v1/chat/completions" })
        await client.disconnect()
    }

    @Test("A server that failed is asked again with the next message")
    func noLockout() async throws {
        let server    = StubServer(.answer(status: 503))
        let client    = makeClient(accounts: [try makeAccount("primary", endpoint: server.address)], maxRetries: 0)
        let sessionID = try await openConfiguredSession(on: client)
        _ = try? await client.prompt(sessionID: sessionID, blocks: [.text("one")])

        server.reply(.stream(chunks: [Self.delta("back"), Data("data: [DONE]\n\n".utf8)]))
        #expect(try await client.prompt(sessionID: sessionID, blocks: [.text("two")]) == "end_turn")
        await client.disconnect()
    }

    @Test("A wait beyond reason is cut to one that can be counted with", arguments: [
        ("1e300", #"{"error":{"message":"slow down"}}"#),
        ("1", #"{"error":{"code":"model_cooldown","reset_seconds":1e300}}"#),
    ])
    func absurdWait(header: String, body: String) throws {
        let now   = Date(timeIntervalSince1970: 1_750_000_000)
        let error = CLIProxyClient.classifyHTTPFailure(
            status : 429,
            headers: ["Retry-After": header],
            body   : Data(body.utf8),
            sentKey: true,
            now    : now
        )
        #expect(error.errorDescription?.isEmpty == false)
        switch error {
            case .rateLimited(let wait): #expect(wait == CLIProxyClient.longestWait)
            case .quotaExhausted(let date): #expect(date == now.addingTimeInterval(CLIProxyClient.longestWait))
            default: Issue.record("Unexpected \(error)")
        }
        #expect(CLIProxyRetryPolicy().delay(afterAttempt: 1, retryAfter: CLIProxyClient.longestWait) == nil)
    }
}
#endif
