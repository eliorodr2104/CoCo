#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// Runs real shells: what is tested is how their output and their end are read.
@Suite("Stdio transport stream", .timeLimit(.minutes(1)))
struct StdioACPTransportStreamTests {

    private func shell(_ script: String, writeLimit: Duration = .seconds(10)) -> StdioACPTransport {
        StdioACPTransport(executable: "/bin/sh", arguments: ["-c", script], writeLimit: writeLimit)
    }

    private func lines(of transport: StdioACPTransport) async -> [String] {
        var lines: [String] = []
        for await line in await transport.incomingLines {
            lines.append(String(decoding: line, as: UTF8.self))
        }
        return lines
    }

    @Test("Lines cut anywhere arrive whole and in order, with the last one the agent did not end")
    func keepsOrderToTheEnd() async throws {
        let transport = shell("""
        i=0; while [ $i -lt 5000 ]; do printf '{"n":%d}\\n' $i; i=$((i+1)); done
        printf '{"n":'; sleep 0.05; printf '5000}'
        """)
        try await transport.start()
        #expect(await lines(of: transport) == (0...5000).map { #"{"n":\#($0)}"# })
    }

    @Test("Something left running with the output open does not keep the lines from ending")
    func endsWithoutTheEndOfTheOutput() async throws {
        let transport = shell("sleep 5 & echo last")
        try await transport.start()
        let started = ContinuousClock.now
        #expect(await lines(of: transport) == ["last"])
        #expect(ContinuousClock.now - started < .seconds(4))
    }

    @Test("Stop ends what the agent started too")
    func stopsTheWholeGroup() async throws {
        let transport = shell("sleep 60 & echo $!; wait")
        try await transport.start()
        var child: pid_t = 0
        for await line in await transport.incomingLines {
            child = pid_t(String(decoding: line, as: UTF8.self)) ?? 0
            break
        }
        try #require(child > 0)
        #expect(kill(child, 0) == 0)

        await transport.stop()
        for _ in 0..<100 where kill(child, 0) == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(kill(child, 0) == -1)
    }

    @Test("An agent that does not read can still be stopped, and the write it left waiting fails")
    func stopsDuringAWrite() async throws {
        let transport = shell("exec sleep 60")
        try await transport.start()
        // More than a pipe holds.
        let write = Task { try await transport.sendLine(Data(count: 1_024 * 1_024)) }
        try await Task.sleep(for: .milliseconds(100))

        await transport.stop()
        await #expect(throws: ProviderError.self) { try await write.value }
    }

    @Test("A write nobody reads gives up in time")
    func limitsAWrite() async throws {
        let transport = shell("exec sleep 60", writeLimit: .milliseconds(100))
        try await transport.start()
        await #expect(throws: ProviderError.transportFailed("The agent stopped reading what it is sent.")) {
            try await transport.sendLine(Data(count: 1_024 * 1_024))
        }
        await transport.stop()
    }
}
#endif
