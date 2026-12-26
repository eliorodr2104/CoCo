import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Terminal registry")
struct TerminalRegistryTests {

    private let options = TerminalLaunchOptions(cwd: URL(filePath: "/tmp"))
    private let one     = TerminalScope(threadID: UUID())
    private let two     = TerminalScope(threadID: UUID())

    private func add(to registry: TerminalRegistry, _ scope: TerminalScope) async throws -> StubTerminalSession {
        try #require(await registry.createSession(scope: scope, options: options) as? StubTerminalSession)
    }

    @Test("A chat has as many terminals as it is given, in their order, and only its own")
    func scopes() async throws {
        let registry = TerminalRegistry(engine: StubTerminalEngine())
        let a = try await add(to: registry, one)
        let b = try await add(to: registry, two)
        let c = try await add(to: registry, one)
        #expect(await registry.sessions(for: one).map(\.id) == [a.id, c.id])
        #expect(await registry.sessions(for: two).map(\.id) == [b.id])
        #expect(await registry.allSessions().map(\.id) == [a.id, b.id, c.id])
        #expect(await registry.session(id: b.id) === b)
        #expect(await registry.session(id: UUID()) == nil)

        await registry.terminateSessions(for: one)
        #expect(await registry.allSessions().map(\.id) == [b.id])
        #expect((a.terminations, b.terminations, c.terminations) == (1, 0, 1))
    }

    @Test("Those that ended first make room, and none that runs or waits to")
    func prunes() async throws {
        let registry = TerminalRegistry(engine: StubTerminalEngine(), maxExitedSessions: 2)
        let idle     = try await add(to: registry, one)
        let running  = try await add(to: registry, one)
        running.startIfNeeded()
        // Made in one order, and ended in another.
        let exited = [try await add(to: registry, one), try await add(to: registry, two), try await add(to: registry, one)]
        exited[0].exit(at: Date(timeIntervalSince1970: 30))
        exited[1].exit(at: Date(timeIntervalSince1970: 10))
        exited[2].exit(at: Date(timeIntervalSince1970: 20))

        let new = try await add(to: registry, two)
        #expect(await registry.allSessions().map(\.id) == [idle, running, exited[0], exited[2], new].map(\.id))
        #expect(exited[1].terminations == 1)
        #expect(idle.terminations == 0)
        #expect(running.terminations == 0)
    }

    @Test("Ending all of them waits for those already ending, and can be repeated")
    func shutdown() async throws {
        let registry = TerminalRegistry(engine: StubTerminalEngine())
        var sessions: [StubTerminalSession] = []
        for _ in 0 ..< 5 {
            let session = try await add(to: registry, one)
            session.startIfNeeded()
            sessions.append(session)
        }
        let first = sessions[0].id
        async let removed : Void = registry.removeAndTerminate(id: first)
        async let again   : Void = registry.removeAndTerminate(id: first)
        async let shutdown: Void = registry.shutdownAll()
        async let twice   : Void = registry.shutdownAll()
        _ = await (removed, again, shutdown, twice)

        let areOver = sessions.allSatisfy { $0.hasExited }
        #expect(areOver)
        #expect(await registry.allSessions().isEmpty)
        await registry.shutdownAll()

        _ = try await add(to: registry, one)
        #expect(await registry.allSessions().count == 1)
    }
}
