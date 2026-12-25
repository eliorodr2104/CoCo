#if os(macOS)
import Foundation

/// Asks `codex app-server` how much of the plan is used. It starts a process for one question, so
/// it does that at most every 15 minutes and stays silent when it gets no answer.
actor CodexLimitsReader {

    static let minimumInterval: TimeInterval = 15 * 60

    private let timeout      : Duration
    private let makeTransport: @Sendable (ACPAgentProfile) -> any ACPTransport
    private var lastAttempt  : Date?
    private var latest       : ProviderLimits?

    init(
        timeout      : Duration = .seconds(8),
        makeTransport: @escaping @Sendable (ACPAgentProfile) -> any ACPTransport = {
            StdioACPTransport(
                executable : $0.executable,
                arguments  : $0.arguments + ["app-server"],
                environment: $0.environment
            )
        }
    ) {
        self.timeout       = timeout
        self.makeTransport = makeTransport
    }

    /// The newest answer, asking again only when the last question is old enough.
    func limits(for profile: ACPAgentProfile, now: Date = .now) async -> ProviderLimits? {
        guard profile.bridge == .codexCLI else { return nil }
        if let lastAttempt, now.timeIntervalSince(lastAttempt) < Self.minimumInterval {
            return latest
        }
        lastAttempt = now

        let peer     = JSONRPCPeer(transport: makeTransport(profile))
        let deadline = Task { [timeout] in
            try await Task.sleep(for: timeout)
            await peer.stop()
        }
        if let answer = await ask(peer), let read = ProviderLimits(codexResult: answer, readAt: now) {
            latest = read
        }
        deadline.cancel()
        await peer.stop()
        return latest
    }

    private func ask(_ peer: JSONRPCPeer) async -> JSONValue? {
        do {
            try await peer.start { _ in }
            // All three go out at once, without a wait for the first answer. The deadline is the limit of them all.
            Task.immediate {
                _ = try? await peer.ask("initialize", ["clientInfo": .object([
                    "name"   : .string("coco"),
                    "title"  : .string("CoCo"),
                    "version": .string("0.1.0"),
                ])], within: nil)
            }
            try await peer.tell("initialized")
            return try await peer.ask("account/rateLimits/read", within: nil)
        } catch {
            return nil
        }
    }
}
#endif
