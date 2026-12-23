#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

struct CodexLimitsReaderTests {

    private static let profile = ACPAgentProfile(provider: .codex, bridge: .codexCLI, executable: "codex")

    nonisolated private static func answering(percent: Double) -> ScriptedACPTransport {
        ScriptedACPTransport { message, transport in
            guard message["method"]?.stringValue == "account/rateLimits/read", let id = message["id"] else { return }

            try? await transport.emitJSON(.object(["method": .string("remoteControl/status/changed")]))
            try? await transport.emitJSON(.object([
                "id"    : id,
                "result": .object(["rateLimits": .object(["primary": .object([
                    "usedPercent"       : .number(percent),
                    "windowDurationMins": .number(10_080),
                ])])]),
            ]))
        }
    }

    @Test("Asks once every 15 minutes and repeats the last answer in between")
    func throttles() async throws {
        let asked  = Mutex(0)
        let reader = CodexLimitsReader { _ in
            Self.answering(percent: asked.withLock { $0 += 1; return Double($0) })
        }
        let start = Date(timeIntervalSince1970: 1_798_023_600)

        #expect(await reader.limits(for: Self.profile, now: start)?.windows.first?.used == 0.01)
        #expect(await reader.limits(for: Self.profile, now: start + 899)?.windows.first?.used == 0.01)
        #expect(asked.withLock { $0 } == 1)
        #expect(await reader.limits(for: Self.profile, now: start + 900)?.windows.first?.used == 0.02)
        #expect(asked.withLock { $0 } == 2)
    }

    @Test("A Codex that cannot start or never answers gives nothing, and is not asked again at once")
    func failsSilently() async throws {
        let silent = ScriptedACPTransport()
        let asked  = Mutex(0)
        let reader = CodexLimitsReader(timeout: .milliseconds(50)) { _ in
            asked.withLock { $0 += 1 }
            return silent
        }
        #expect(await reader.limits(for: Self.profile) == nil)
        #expect(await reader.limits(for: Self.profile) == nil)
        #expect(asked.withLock { $0 } == 1)
        #expect(await silent.didStop())

        let missing = CodexLimitsReader { _ in ScriptedACPTransport(startError: .executableNotFound("codex")) }
        #expect(await missing.limits(for: Self.profile) == nil)
    }
}
#endif
