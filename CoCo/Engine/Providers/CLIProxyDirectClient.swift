#if os(macOS)
import Foundation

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
    private let secret                   : @Sendable (String) throws -> String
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
        secret                  : @escaping @Sendable (String) throws -> String = { try KeychainSecretStore.secret(forRef: $0) },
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
            let key: String? = first.keyRef.flatMap { try? secret($0) }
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

        let task = Task<Result<(String, TurnUsage?, String), CLIProxyError>, Never> {
            await self.executeTurnWithRouting(
                sessionID: sessionID,
                model    : model,
                effort   : selection.effort,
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
            if !assistantText.isEmpty {
                sessions[sessionID]?.append(.object([
                    "role"   : .string("assistant"),
                    "content": .string(assistantText),
                ]))
            }
            if let usage {
                lastUsageBySession[sessionID] = usage
            }
            continuation.yield(.agentMessageEnded(sessionID: sessionID))
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: stopReason))
            return stopReason

        case .failure(let error):
            // Do not keep failed user prompt duplicated in history if nothing came back.
            if sessions[sessionID]?.last == history.last {
                sessions[sessionID]?.removeLast()
            }
            let stopReason = (error == .cancelled || cancelledSessions.contains(sessionID)) ? "cancelled" : "error"
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: stopReason))
            if stopReason == "cancelled" {
                return "cancelled"
            }
            throw error.toProviderError(provider: provider)
        }
    }

    func cancel(sessionID: String) async throws(ProviderError) {
        cancelledSessions.insert(sessionID)
        activeCancels[sessionID]?()
    }

    /// Snapshots router health states for UI display.
    func accountHealthSnapshot(at now: Date = .now) async -> [String: CLIProxyAccountHealth] {
        await router.allHealthStates(for: config.accounts, at: now)
    }

    // MARK: - Routing, Failover & Retry Execution

    private func executeTurnWithRouting(
        sessionID: String,
        model    : String,
        effort   : ReasoningEffort,
        messages : [JSONValue]
    ) async -> Result<(String, TurnUsage?, String), CLIProxyError> {
        var triedAccountIDs: Set<String> = []
        var lastError: CLIProxyError?

        while true {
            if Task.isCancelled || cancelledSessions.contains(sessionID) {
                return .failure(.cancelled)
            }

            let candidates = await router.orderedCandidates(
                from          : config.accounts,
                strategy      : config.routingStrategy,
                fixedAccountID: config.fixedAccountID,
                sessionID     : sessionID,
                excluding     : triedAccountIDs
            )
            guard let account = candidates.first else {
                if let lastError {
                    return .failure(lastError)
                }
                let states = await router.allHealthStates(for: config.accounts)
                let summary = Self.describeNoUsableAccount(states: states)
                await recordDiagnostic(phase: .request, direction: .local, kind: "chat/completions", outcome: "no_usable_account")
                return .failure(.noUsableAccount(summary: summary))
            }
            triedAccountIDs.insert(account.id)

            guard let endpoint = account.endpoint else {
                lastError = .invalidResponse
                continue
            }

            let key: String?
            if let keyRef = account.keyRef {
                do {
                    key = try secret(keyRef)
                } catch {
                    lastError = .unauthorized(status: 401, sentKey: false)
                    if let transition = await router.recordFailure(accountID: account.id, error: lastError!) {
                        await notifyTransition(transition, kind: "auth_key_unreadable")
                    }
                    if config.routingStrategy == .fixed {
                        return .failure(lastError!)
                    }
                    continue
                }
            } else {
                key = nil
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
                    return .failure(.cancelled)
                }
                lastError = failure.error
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
                    return .failure(failure.error)
                }
                if config.accounts.count > triedAccountIDs.count {
                    continuation.yield(.notice(sessionID: sessionID, .retrying("Switching account")))
                }
            }
        }
    }

    private struct AttemptFailure: Error, Sendable {
        let error           : CLIProxyError
        let hasEmittedOutput: Bool
    }

    private func runAttempts(
        sessionID: String,
        account  : CLIProxyDirectLaunchConfig.Account,
        endpoint : CLIProxyEndpoint,
        key      : String?,
        model    : String,
        effort   : ReasoningEffort,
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
                    do {
                        try await retryPolicy.sleep(wait)
                    } catch {
                        return .failure(AttemptFailure(error: .cancelled, hasEmittedOutput: failure.hasEmittedOutput))
                    }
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
            final class StreamAccumulator: @unchecked Sendable {
                private let lock = NSLock()
                private var text = ""
                private var emitted = false
                private var finishReason = "end_turn"
                private var usage: TurnUsage?
                private var streamError: CLIProxyError?

                func recordThought() {
                    lock.lock(); emitted = true; lock.unlock()
                }
                func recordContent(_ delta: String) {
                    lock.lock(); text += delta; emitted = true; lock.unlock()
                }
                func recordFinish(_ reason: String) {
                    lock.lock(); finishReason = reason; lock.unlock()
                }
                func recordUsage(_ next: TurnUsage) {
                    lock.lock(); usage = next; lock.unlock()
                }
                func recordError(_ error: CLIProxyError) {
                    lock.lock(); streamError = error; lock.unlock()
                }
                func snapshot() -> (text: String, emitted: Bool, finish: String, usage: TurnUsage?, error: CLIProxyError?) {
                    lock.lock(); defer { lock.unlock() }
                    return (text, emitted, finishReason, usage, streamError)
                }
            }

            let accumulator = StreamAccumulator()
            let continuation = self.continuation
            do {
                try await client.streamChat(payload, at: endpoint, key: key) { event in
                    switch event {
                    case .thoughtDelta(let delta):
                        accumulator.recordThought()
                        continuation.yield(.agentThoughtChunk(sessionID: sessionID, text: delta))
                    case .contentDelta(let delta):
                        accumulator.recordContent(delta)
                        continuation.yield(.agentMessageChunk(sessionID: sessionID, text: delta))
                    case .finishReason(let reason):
                        accumulator.recordFinish(Self.normalizeStopReason(reason))
                    case .usage(let usage):
                        accumulator.recordUsage(usage)
                    case .error(_, let code):
                        let lowered = (code ?? "").lowercased()
                        if lowered.contains("quota") || lowered == "model_cooldown" {
                            accumulator.recordError(.quotaExhausted(resetsAt: nil))
                        } else if lowered.contains("rate_limit") {
                            accumulator.recordError(.rateLimited(retryAfter: nil))
                        } else {
                            accumulator.recordError(.invalidResponse)
                        }
                    case .done:
                        break
                    }
                }
            } catch {
                let snap = accumulator.snapshot()
                return .failure(AttemptFailure(error: error, hasEmittedOutput: snap.emitted))
            }

            let snap = accumulator.snapshot()
            if let error = snap.error {
                return .failure(AttemptFailure(error: error, hasEmittedOutput: snap.emitted))
            }
            if let usage = snap.usage,
               let totalContext = Self.contextTotal(of: usage) {
                continuation.yield(.contextUpdated(sessionID: sessionID, tokens: totalContext, window: nil))
            }
            return .success((snap.text, snap.usage, snap.finish))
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
                return .failure(AttemptFailure(error: error, hasEmittedOutput: false))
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

    private static func describeNoUsableAccount(states: [String: CLIProxyAccountHealth]) -> String {
        guard !states.isEmpty else {
            return "No CLIProxyAPI accounts are configured. Add an address in Settings → Providers."
        }
        let values = Array(states.values)
        if values.allSatisfy({ $0.category == .disabled }) {
            return "All CLIProxyAPI accounts are disabled. Enable one in Settings → Providers."
        }
        if values.contains(where: { $0.category == .authenticationFailure }) {
            return "No usable CLIProxyAPI account: check the saved API key in Settings → Providers."
        }
        if values.contains(where: { $0.category == .quotaExhausted }) {
            let earliest = values.compactMap(\.nextRecoveryDate).min()
            if let earliest {
                return "All CLIProxyAPI accounts have exhausted their quota (earliest reset \(earliest.formatted(date: .omitted, time: .shortened)))."
            }
            return "All CLIProxyAPI accounts have exhausted their quota."
        }
        if values.contains(where: { $0.category == .rateLimited }) {
            return "All CLIProxyAPI accounts are currently rate limited. Try again shortly."
        }
        return "No healthy CLIProxyAPI account is currently available."
    }
}
#endif
