#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// Without its guard, a write to an agent that is gone raises SIGPIPE and ends the test process.
@Suite("Stdio transport", .timeLimit(.minutes(1)))
struct StdioACPTransportTests {

    private func shell(_ script: String) -> StdioACPTransport {
        StdioACPTransport(executable: "/bin/sh", arguments: ["-c", script])
    }

    @Test("Writing to an agent that no longer reads is an error")
    func closedInput() async throws {
        // It stays alive, so the transport cannot have noticed an end: only the write itself can fail.
        let transport = shell("exec 0<&-; echo ready; exec sleep 30")
        try await transport.start()
        let lines = await transport.incomingLines
        for await _ in lines { break }

        let error = await #expect(throws: ProviderError.self) { try await transport.sendLine(Data("{}".utf8)) }
        await transport.stop()
        guard case .transportFailed? = error else {
            Issue.record("Expected a failed write, not \(String(describing: error))")
            return
        }
    }

    @Test("Writing to an agent that ended is an error, whether or not its end was noticed")
    func endedAgent() async throws {
        let transport = shell("exit 0")
        try await transport.start()
        await #expect(throws: ProviderError.self) {
            // Far more than a pipe holds, so it cannot all be written before the agent ends.
            while true { try await transport.sendLine(Data(count: 1_024 * 1_024)) }
        }
        await transport.stop()
    }
}
#endif
