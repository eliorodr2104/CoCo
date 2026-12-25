import Foundation
@testable import CoCo

/// Deterministic in-memory `ACPTransport` test double driven by explicit line injection.
actor ScriptedACPTransport: ACPTransport {

    typealias SendHandler = @Sendable (JSONValue, ScriptedACPTransport) async -> Void

    let incomingLines: AsyncStream<Data>

    private let lineYield: AsyncStream<Data>.Continuation
    private var sentPayloads: [Data] = []
    private var started = false
    private var stopped = false
    private var startError: ProviderError?
    private var onSend: SendHandler?
    private var sentWaiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    init(
        startError: ProviderError? = nil,
        onSend: SendHandler? = nil
    ) {
        self.startError = startError
        self.onSend = onSend

        var capturedContinuation: AsyncStream<Data>.Continuation?
        self.incomingLines = AsyncStream<Data> { continuation in
            capturedContinuation = continuation
        }
        guard let continuation = capturedContinuation else {
            preconditionFailure("AsyncStream builder must run synchronously")
        }
        self.lineYield = continuation
    }

    func setSendHandler(_ handler: SendHandler?) {
        onSend = handler
    }

    func start() async throws(ProviderError) {
        if let startError {
            throw startError
        }
        started = true
    }

    func sendLine(_ data: Data) async throws(ProviderError) {
        guard started, !stopped else {
            throw .processNotRunning
        }
        sentPayloads.append(data)
        resumeWaitersIfSatisfied()

        if let onSend, let decoded = try? JSONDecoder().decode(JSONValue.self, from: data) {
            await onSend(decoded, self)
        }
    }

    func stop() async {
        stopped = true
        lineYield.finish()
    }

    func recentDiagnostics() async -> String {
        ""
    }

    func emitRaw(_ data: Data) {
        lineYield.yield(data)
    }

    func emitJSON(_ value: JSONValue) throws {
        let data = try JSONEncoder().encode(value)
        lineYield.yield(data)
    }

    func closeIncoming() {
        lineYield.finish()
    }

    func sentMessages() -> [JSONValue] {
        let decoder = JSONDecoder()
        return sentPayloads.compactMap { try? decoder.decode(JSONValue.self, from: $0) }
    }

    func sentCount() -> Int {
        sentPayloads.count
    }

    func didStop() -> Bool {
        stopped
    }

    func waitForSentCount(_ count: Int) async {
        if sentPayloads.count >= count { return }
        await withCheckedContinuation { continuation in
            sentWaiters.append((count: count, continuation: continuation))
        }
    }

    private func resumeWaitersIfSatisfied() {
        var remaining: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []
        for waiter in sentWaiters {
            if sentPayloads.count >= waiter.count {
                waiter.continuation.resume()
            } else {
                remaining.append(waiter)
            }
        }
        sentWaiters = remaining
    }
}
