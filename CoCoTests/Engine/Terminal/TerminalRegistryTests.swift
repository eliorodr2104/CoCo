import Darwin
import Foundation
import Synchronization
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
        try await TerminalBench.wait { exited[1].terminations == 1 }
        #expect(idle.terminations == 0)
        #expect(running.terminations == 0)
    }

    @Test("Each end is told, of a shell or of its terminal, and none of a shutdown")
    func tellsOfEnds() async throws {
        let registry = TerminalRegistry(engine: StubTerminalEngine())
        let ends     = Mutex(0)
        await registry.setOnEnd { ends.withLock { $0 += 1 } }
        let exits  = try await add(to: registry, one)
        let closed = try await add(to: registry, one)
        _ = try await add(to: registry, two)
        #expect(ends.withLock { $0 } == 0)

        exits.exit(at: .now)
        try await TerminalBench.wait { ends.withLock { $0 } == 1 }
        await registry.removeAndTerminate(id: closed.id)
        #expect(ends.withLock { $0 } == 2)
        await registry.removeAndTerminate(id: UUID())
        await registry.shutdownAll()
        #expect(ends.withLock { $0 } == 2)
    }

    @Test("Room is made as soon as one too many ends, with none made after it and none that runs let go")
    func prunesAtOnce() async throws {
        let registry = TerminalRegistry(engine: StubTerminalEngine())
        let running  = try await add(to: registry, two)
        running.startIfNeeded()
        var sessions: [StubTerminalSession] = []
        for _ in 0 ..< 10 {
            sessions.append(try await add(to: registry, one))
        }
        // The one that ended first is being read.
        sessions[0].isAttached = true
        for (index, session) in sessions.enumerated() {
            session.exit(at: Date(timeIntervalSince1970: Double(index)))
        }
        try await TerminalBench.wait { sessions[1].terminations == 1 && sessions[2].terminations == 1 }
        #expect(await registry.allSessions().map(\.id) == ([running, sessions[0]] + sessions[3...]).map(\.id))
        #expect(sessions.map(\.terminations).reduce(0, +) == 2)
        #expect(running.terminations == 0)
    }

    @Test("What is asked for while all of them end is not let in, and never starts")
    func admission() async throws {
        let registry = TerminalRegistry(engine: StubTerminalEngine())
        let session  = try await add(to: registry, one)
        var late: StubTerminalSession?
        session.onTerminate = { [options, two] in
            #expect(await registry.isShuttingDown)
            late = await registry.createSession(scope: two, options: options) as? StubTerminalSession
        }
        await registry.shutdownAll()
        let refused = try #require(late)
        refused.startIfNeeded()
        #expect(refused.hasExited && refused.terminations == 1)
        #expect(await registry.allSessions().isEmpty)
        #expect(await !registry.isShuttingDown)
    }

    @Test("Nor is one that was being made when all of them began to end, though it is made after")
    func inFlight() async throws {
        let shared   = Mutex<TerminalRegistry?>(nil)
        let registry = TerminalRegistry(engine: StubTerminalEngine {
            // A whole shutdown in the middle: with no terminal to end, it needs nothing of the main thread held here.
            let isOver = Mutex(false)
            Task.detached {
                await shared.withLock { $0 }?.shutdownAll()
                isOver.withLock { $0 = true }
            }
            while !isOver.withLock({ $0 }) { usleep(1000) }
        })
        shared.withLock { $0 = registry }
        let session = try await add(to: registry, one)
        #expect(session.hasExited && session.terminations == 1)
        #expect(await registry.allSessions().isEmpty)
    }

    @Test("One that would not end is told from those that did")
    func stuck() async throws {
        let registry = TerminalRegistry(engine: StubTerminalEngine())
        let stuck    = try await add(to: registry, one)
        _ = try await add(to: registry, one)
        stuck.isStuck = true
        await registry.shutdownAll()
        #expect(await registry.stuckSessions == [stuck.id])
        await registry.shutdownAll()
        #expect(await registry.stuckSessions.isEmpty)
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
