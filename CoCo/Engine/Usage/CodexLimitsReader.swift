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

        let transport = makeTransport(profile)
        let deadline  = Task { [timeout] in
            try await Task.sleep(for: timeout)
            await transport.stop()
        }
        if let answer = await Self.ask(transport), let read = ProviderLimits(codexResult: answer, readAt: now) {
            latest = read
        }
        deadline.cancel()
        await transport.stop()
        return latest
    }

    private static func ask(_ transport: any ACPTransport) async -> JSONValue? {
        let messages: [JSONValue] = [
            .object([
                "method": .string("initialize"),
                "id"    : .number(1),
                "params": .object([
                    "clientInfo": .object([
                        "name"   : .string("coco"),
                        "title"  : .string("CoCo"),
                        "version": .string("0.1.0"),
                    ]),
                ]),
            ]),
            .object(["method": .string("initialized")]),
            .object(["method": .string("account/rateLimits/read"), "id": .number(2)]),
        ]
        do {
            try await transport.start()
            for message in messages {
                try await transport.sendLine(try JSONEncoder().encode(message))
            }
        } catch {
            return nil
        }
        for await line in transport.incomingLines {
            guard let reply = try? JSONDecoder().decode(JSONValue.self, from: line),
                  reply["id"]?.intValue == 2 else { continue }

            return reply["result"]
        }
        return nil
    }
}
#endif
