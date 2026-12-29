#if os(macOS)
import Foundation
import Synchronization

/// Direct OpenAI-compatible HTTP implementation of `ProviderClientProtocol` for CLIProxyAPI.
/// Supports streaming SSE, non-streaming JSON, reasoning deltas, safe pre-output failover,
/// bounded backoff retries, session affinity, cancellation, and secret-free diagnostics.
actor CLIProxyDirectClient: ProviderClientProtocol {

    nonisolated let provider: ModelProvider
    nonisolated let updates : AsyncStream<ProviderSessionUpdate>

    private let continuation             : AsyncStream<ProviderSessionUpdate>.Continuation
    private let config                   : CLIProxyDirectLaunchConfig
    private let client                   : CLIProxyClient
    private let router                   : CLIProxyAccountRouter
    private let retryPolicy              : CLIProxyRetryPolicy
    private let diagnostics              : ProviderDiagnosticsStore
    /// Nil when the key could not be read.
    private let secret                   : @Sendable (_ ref: String) -> String?
    private let onAccountStateTransition : (@Sendable () async -> Void)?

    private var state                    : ProviderConnectionState = .disconnected
    private var sessions                 : [String: [JSONValue]] = [:]
    private var selections               : [String: ModelSelection] = [:]
    private var activeCancels            : [String: @Sendable () -> Void] = [:]
    private var cancelledSessions        : Set<String> = []
    private var lastUsageBySession       : [String: TurnUsage] = [:]
    private var availableModels          : [ModelInfo] = []

    init(
        provider                : ModelProvider,
        config                  : CLIProxyDirectLaunchConfig,
        client                  : CLIProxyClient? = nil,
        router                  : CLIProxyAccountRouter = CLIProxyAccountRouter(),
        retryPolicy             : CLIProxyRetryPolicy? = nil,
        diagnostics             : ProviderDiagnosticsStore = ProviderDiagnosticsStore(),
        secret                  : @escaping @Sendable (_ ref: String) -> String? = { try? KeychainSecretStore.secret(forRef: $0) },
        onAccountStateTransition: (@Sendable () async -> Void)? = nil
    ) {
        self.provider                 = provider
        self.config                   = config
        self.client                   = client ?? CLIProxyClient(
            session         : CLIProxyClient.makeSession(timeout: 15),
            streamingSession: CLIProxyClient.makeStreamingSession(requestTimeout: config.requestTimeoutSeconds)
        )
        self.router                   = router
        self.retryPolicy              = retryPolicy ?? CLIProxyRetryPolicy(maxRetries: config.maxRetryAttempts)
        self.diagnostics              = diagnostics
        self.secret                   = secret
        self.onAccountStateTransition = onAccountStateTransition

        let (stream, continuation) = AsyncStream.makeStream(of: ProviderSessionUpdate.self)
        self.updates      = stream
        self.continuation = continuation
    }

    func connectionState() async -> ProviderConnectionState {
        state
    }

    func connect() async throws(ProviderError) {
        guard config.accounts.contains(where: { $0.isEnabled && $0.endpoint != nil }) else {
            let err = ProviderError.notReady("\(provider.title) has no enabled server address.")
            state = .failed(reason: err.localizedDescription)
            continuation.yield(.connectionStateChanged(provider: provider, state: state))
            throw err
        }
        if let first = config.accounts.first(where: { $0.isEnabled && $0.endpoint != nil }),
           let endpoint = first.endpoint {
            let key: String? = first.keyRef.flatMap(secret)
            if let discovered = try? await client.models(at: endpoint, key: key), !discovered.isEmpty {
                availableModels = discovered.map(\.info)
            }
        }
        state = .ready(
            agentName   : "\(provider.title) (Direct API)",
            capabilities: ProviderCapabilities(
                loadSession    : true,
                imageInput     : true,
                supportsMCPHTTP: false,
                supportsMCPSSE : false
            )
        )
        continuation.yield(.connectionStateChanged(provider: provider, state: state))
        await recordDiagnostic(phase: .initialize, direction: .local, kind: "direct/connect", outcome: "ready")
    }

    func disconnect() async {
        for (sessionID, cancel) in activeCancels {
            cancelledSessions.insert(sessionID)
            cancel()
        }
        activeCancels.removeAll()
        state = .disconnected
        continuation.yield(.connectionStateChanged(provider: provider, state: state))
    }

    func newSession(
        cwd       : String,
        mcpServers: [MCPServerConfig]
    ) async throws(ProviderError) -> String {
        guard state.isReady else {
            throw .notReady("\(provider.title) is not connected.")
        }
        let id = UUID().uuidString
        sessions[id] = []
        return id
    }

    func openSession(
        cwd        : String,
        mcpServers : [MCPServerConfig],
        from origin: SessionOrigin
    ) async throws(ProviderError) -> OpenedSession {
        guard state.isReady else {
            throw .notReady("\(provider.title) is not connected.")
        }
        switch origin {
        case .resume(let existing) where sessions[existing] != nil:
            return OpenedSession(id: existing, remembers: true)
        default:
            let id = UUID().uuidString
            sessions[id] = []
            return OpenedSession(id: id, remembers: false)
        }
    }

    func sessionOptions(sessionID: String) async -> ProviderSessionOptions {
        ProviderSessionOptions(availableModels: availableModels)
    }

    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ProviderError) {
        selections[sessionID] = selection
    }

    func remoteSessionID(for sessionID: String) async -> String? {
        sessions[sessionID] == nil ? nil : sessionID
    }

    func lastTurnUsage(for sessionID: String) async -> TurnUsage? {
        lastUsageBySession[sessionID]
    }

    @discardableResult
    func prompt(
        sessionID: String,
        blocks   : [ProviderContentBlock]
    ) async throws(ProviderError) -> String {
        guard state.isReady else {
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: "error"))
            throw .notReady("\(provider.title) is not connected.")
        }
        guard let selection = selections[sessionID] else {
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: "error"))
            throw .notReady("Choose a model before sending a message.")
        }
        let rawModel = selection.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = rawModel.isEmpty ? (availableModels.first?.id ?? "") : rawModel
        guard !model.isEmpty else {
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: "error"))
            throw .notReady("Select a model from \(provider.title) in the model picker first.")
        }

        cancelledSessions.remove(sessionID)
        var history = sessions[sessionID] ?? []
        history.append(Self.userMessage(from: blocks))
        sessions[sessionID] = history

        let task = Task<Result<(String, TurnUsage?, String), AttemptFailure>, Never> {
            await self.executeTurnWithRouting(
                sessionID: sessionID,
                model    : model,
                // None for a server that never said which levels it knows: it would refuse the whole request.
                effort   : selection.acceptedEffort(),
                messages : history
            )
        }
        activeCancels[sessionID] = { task.cancel() }
        defer {
            activeCancels.removeValue(forKey: sessionID)
            cancelledSessions.remove(sessionID)
        }

        let outcome = await task.value
        switch outcome {
        case .success(let (assistantText, usage, stopReason)):
            remember(assistantText, in: sessionID)
            if let usage {
                lastUsageBySession[sessionID] = usage
            }
            continuation.yield(.agentMessageEnded(sessionID: sessionID))
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: stopReason))
            return stopReason

        case .failure(let failure):
            let isCancelled = failure.error == .cancelled || cancelledSessions.contains(sessionID)
            // What the chat shows, the next message can refer to. Only one that got no answer is forgotten: it is
            // sent again.
            if isCancelled || failure.hasEmittedOutput {
                remember(failure.partialText, in: sessionID)
            } else {
                _ = sessions[sessionID]?.popLast()
            }
            let stopReason = isCancelled ? "cancelled" : "error"
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: stopReason))
            if isCancelled {
                return stopReason
            }
            throw failure.error.toProviderError(provider: provider)
        }
    }

    private func remember(_ answer: String, in sessionID: String) {
        guard !answer.isEmpty else { return }

        sessions[sessionID]?.append(.object([
            "role"   : .string("assistant"),
            "content": .string(answer),
        ]))
    }

    func cancel(sessionID: String) async throws(ProviderError) {
        cancelledSessions.insert(sessionID)
        activeCancels[sessionID]?()
    }

    // MARK: - Routing, Failover & Retry Execution

    private func executeTurnWithRouting(
        sessionID: String,
        model    : String,
        effort   : ReasoningEffort?,
        messages : [JSONValue]
    ) async -> Result<(String, TurnUsage?, String), AttemptFailure> {
        var triedAccountIDs: Set<String> = []
        var lastFailure: AttemptFailure?

        while true {
            if Task.isCancelled || cancelledSessions.contains(sessionID) {
                return .failure(AttemptFailure(error: .cancelled))
            }

            let candidates = await router.orderedCandidates(
                from          : config.accounts,
                strategy      : config.routingStrategy,
                fixedAccountID: config.fixedAccountID,
                sessionID     : sessionID,
                excluding     : triedAccountIDs
            )
            guard let account = candidates.first else {
                if let lastFailure {
                    return .failure(lastFailure)
                }
                await recordDiagnostic(phase: .request, direction: .local, kind: "chat/completions", outcome: "no_usable_account")
                return .failure(AttemptFailure(error: .noUsableAccount(summary: noUsableAccount)))
            }
            triedAccountIDs.insert(account.id)

            guard let endpoint = account.endpoint else {
                lastFailure = AttemptFailure(error: .invalidResponse)
                continue
            }

            let key = account.keyRef.flatMap(secret)
            // Never without the key that was saved: the server would answer about another account, or not at all.
            if account.keyRef != nil, key == nil {
                let failure = AttemptFailure(error: .unauthorized(status: 401, sentKey: false))
                if let transition = await router.recordFailure(accountID: account.id, error: failure.error) {
                    await notifyTransition(transition, kind: "auth_key_unreadable")
                }
                guard config.routingStrategy != .fixed else { return .failure(failure) }

                lastFailure = failure
                continue
            }

            await router.markSelected(accountID: account.id, sessionID: sessionID)
            let result = await runAttempts(
                sessionID: sessionID,
                account  : account,
                endpoint : endpoint,
                key      : key,
                model    : model,
                effort   : effort,
                messages : messages
            )

            switch result {
            case .success(let payload):
                let recovered = await router.recordSuccess(accountID: account.id, sessionID: sessionID)
                if recovered {
                    await notifyTransition(.healthy, kind: "account_recovered")
                }
                await recordDiagnostic(phase: .request, direction: .incoming, kind: "chat/completions", outcome: "ok")
                return .success(payload)

            case .failure(let failure):
                if failure.error == .cancelled || Task.isCancelled || cancelledSessions.contains(sessionID) {
                    await recordDiagnostic(phase: .request, direction: .incoming, kind: "chat/completions", outcome: "cancelled")
                    return .failure(failure.cancelled)
                }
                lastFailure = failure
                await recordDiagnostic(
                    phase    : .request,
                    direction: .incoming,
                    kind     : "chat/completions",
                    outcome  : failure.error.accountHealth()?.category.rawValue ?? "error"
                )
                if let transition = await router.recordFailure(accountID: account.id, error: failure.error) {
                    await notifyTransition(transition, kind: "account_state_transition")
                }
                if case .quotaExhausted(let resetsAt) = failure.error {
                    continuation.yield(.notice(sessionID: sessionID, .limitReached(resetsAt: resetsAt)))
                }

                // Never fail over or duplicate a request once partial output has already been streamed.
                guard !failure.hasEmittedOutput,
                      failure.error.shouldFailover,
                      config.routingStrategy != .fixed else {
                    return .failure(failure)
                }
                if config.accounts.count > triedAccountIDs.count {
                    continuation.yield(.notice(sessionID: sessionID, .retrying("Switching account")))
                }
            }
        }
    }

    private struct AttemptFailure: Error, Sendable {
        var error           : CLIProxyError
        var hasEmittedOutput = false
        /// What of the answer the chat already shows.
        var partialText      = ""

        var cancelled: AttemptFailure {
            var copy = self
            copy.error = .cancelled
            return copy
        }
    }

    /// What a stream has brought so far.
    private struct Received: Sendable {
        var text         = ""
        var hasOutput    = false
        var finishReason = "end_turn"
        var usage        : TurnUsage?
        var error        : CLIProxyError?
    }

    private func runAttempts(
        sessionID: String,
        account  : CLIProxyDirectLaunchConfig.Account,
        endpoint : CLIProxyEndpoint,
        key      : String?,
        model    : String,
        effort   : ReasoningEffort?,
        messages : [JSONValue]
    ) async -> Result<(String, TurnUsage?, String), AttemptFailure> {
        let payload = CLIProxyClient.ChatRequest(
            model          : model,
            messages       : messages,
            stream         : config.prefersStreaming,
            sessionID      : sessionID,
            reasoningEffort: effort,
            timeoutSeconds : config.requestTimeoutSeconds
        )

        var attempt = 1
        while true {
            let single = await performSingleAttempt(
                payload  : payload,
                sessionID: sessionID,
                endpoint : endpoint,
                key      : key
            )
            switch single {
            case .success(let value):
                return .success(value)
            case .failure(let failure):
                if retryPolicy.shouldRetry(
                    error           : failure.error,
                    hasEmittedOutput: failure.hasEmittedOutput,
                    attempt         : attempt
                ) {
                    let retryAfter: TimeInterval? = {
                        switch failure.error {
                        case .rateLimited(let delay), .serviceUnavailable(_, let delay): delay
                        default: nil
                        }
                    }()
                    guard let wait = retryPolicy.delay(afterAttempt: attempt, retryAfter: retryAfter) else {
                        return .failure(failure)
                    }
                    continuation.yield(.notice(
                        sessionID: sessionID,
                        .retrying("Retrying \(account.label)", attempt: attempt + 1, of: retryPolicy.maxAttempts)
                    ))
                    await retryPolicy.sleep(wait)
                    guard !Task.isCancelled else { return .failure(failure.cancelled) }

                    attempt += 1
                    continue
                }
                return .failure(failure)
            }
        }
    }

    private func performSingleAttempt(
        payload  : CLIProxyClient.ChatRequest,
        sessionID: String,
        endpoint : CLIProxyEndpoint,
        key      : String?
    ) async -> Result<(String, TurnUsage?, String), AttemptFailure> {
        if payload.stream {
            let received     = Mutex(Received())
            let continuation = self.continuation
            do {
                try await client.streamChat(payload, at: endpoint, key: key) { event in
                    switch event {
                    case .thoughtDelta(let delta):
                        received.withLock { $0.hasOutput = true }
                        continuation.yield(.agentThoughtChunk(sessionID: sessionID, text: delta))
                    case .contentDelta(let delta):
                        received.withLock {
                            $0.text     += delta
                            $0.hasOutput = true
                        }
                        continuation.yield(.agentMessageChunk(sessionID: sessionID, text: delta))
                    case .finishReason(let reason):
                        received.withLock { $0.finishReason = Self.normalizeStopReason(reason) }
                    case .usage(let usage):
                        received.withLock { $0.usage = usage }
                    case .error(_, let code):
                        received.withLock { $0.error = Self.streamError(code: code) }
                    case .done:
                        break
                    }
                }
            } catch {
                let snap = received.withLock { $0 }
                return .failure(AttemptFailure(error: error, hasEmittedOutput: snap.hasOutput, partialText: snap.text))
            }

            let snap = received.withLock { $0 }
            if let error = snap.error {
                return .failure(AttemptFailure(error: error, hasEmittedOutput: snap.hasOutput, partialText: snap.text))
            }
            if let usage = snap.usage,
               let totalContext = Self.contextTotal(of: usage) {
                continuation.yield(.contextUpdated(sessionID: sessionID, tokens: totalContext, window: nil))
            }
            return .success((snap.text, snap.usage, snap.finishReason))
        } else {
            do {
                let answer = try await client.completeChat(payload, at: endpoint, key: key)
                if let thought = answer.thought, !thought.isEmpty {
                    continuation.yield(.agentThoughtChunk(sessionID: sessionID, text: thought))
                }
                if !answer.text.isEmpty {
                    continuation.yield(.agentMessageChunk(sessionID: sessionID, text: answer.text))
                }
                if let usage = answer.usage,
                   let totalContext = Self.contextTotal(of: usage) {
                    continuation.yield(.contextUpdated(sessionID: sessionID, tokens: totalContext, window: nil))
                }
                return .success((answer.text, answer.usage, Self.normalizeStopReason(answer.finishReason)))
            } catch {
                return .failure(AttemptFailure(error: error))
            }
        }
    }

    private func notifyTransition(_ transition: CLIProxyAccountHealth, kind: String) async {
        await recordDiagnostic(phase: .transport, direction: .local, kind: kind, outcome: transition.category.rawValue)
        if let onAccountStateTransition {
            Task { await onAccountStateTransition() }
        }
    }

    private func recordDiagnostic(
        phase    : ProviderDiagnosticEvent.Phase,
        direction: ProviderDiagnosticEvent.Direction,
        kind     : String,
        outcome  : String
    ) async {
        await diagnostics.record(ProviderDiagnosticEvent(
            provider       : provider,
            phase          : phase,
            direction      : direction,
            kind           : kind,
            outcome        : outcome,
            withheldContent: true
        ))
    }

    // MARK: - Formatting Helpers

    private static func userMessage(from blocks: [ProviderContentBlock]) -> JSONValue {
        let hasImage = blocks.contains {
            if case .image = $0 { true } else { false }
        }
        if !hasImage {
            let joined = blocks.compactMap(\.plainText).joined(separator: "\n\n")
            return .object([
                "role"   : .string("user"),
                "content": .string(joined),
            ])
        }
        var parts: [JSONValue] = []
        for block in blocks {
            switch block {
            case .image(let base64Data, let mimeType):
                parts.append(.object([
                    "type"     : .string("image_url"),
                    "image_url": .object(["url": .string("data:\(mimeType);base64,\(base64Data)")]),
                ]))
            default:
                if let text = block.plainText, !text.isEmpty {
                    parts.append(.object([
                        "type": .string("text"),
                        "text": .string(text),
                    ]))
                }
            }
        }
        return .object([
            "role"   : .string("user"),
            "content": .array(parts),
        ])
    }

    private static func streamError(code: String?) -> CLIProxyError {
        let code = (code ?? "").lowercased()
        if code.contains("quota") || code == "model_cooldown" { return .quotaExhausted(resetsAt: nil) }
        if code.contains("rate_limit") { return .rateLimited(retryAfter: nil) }
        return .invalidResponse
    }

    private static func normalizeStopReason(_ raw: String) -> String {
        switch raw.lowercased() {
        case "stop", "end_turn": "end_turn"
        case "length":           "max_tokens"
        default:                 raw
        }
    }

    private static func contextTotal(of usage: TurnUsage) -> Int? {
        let input = usage.inputTokens ?? 0
        let cached = usage.cachedTokens ?? 0
        let total = input + cached
        return total > 0 ? total : nil
    }

    private var noUsableAccount: String {
        if config.accounts.isEmpty {
            "No \(provider.title) accounts are configured. Add an address in Settings → Providers."
        } else if config.accounts.contains(where: \.isEnabled) {
            "The account chosen for \(provider.title) is off or was removed. Choose another in Settings → Providers."
        } else {
            "All \(provider.title) accounts are disabled. Enable one in Settings → Providers."
        }
    }
}
#endif
