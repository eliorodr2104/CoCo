#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// No shell is started here.
@MainActor
@Suite("Provider command run")
struct ProviderCommandRunTests {

    private let registry = TerminalRegistry(engine: StubTerminalEngine())

    private func begin(_ run: ProviderCommandRun) async throws -> (Task<Bool, Never>, StubTerminalSession) {
        let task = Task { await run.start("codex login", in: registry) }
        for _ in 0 ..< 500 where run.session == nil { try? await Task.sleep(for: .milliseconds(2)) }
        return (task, try #require(run.session as? StubTerminalSession))
    }

    @Test("The command runs in a shell that ends with it, and it is told that it went well")
    func ends() async throws {
        let run = ProviderCommandRun()
        let (task, session) = try await begin(run)
        #expect(session.commands == ["codex login; exit⏎"])
        #expect(session.cwd == FileManager.default.homeDirectoryForCurrentUser)
        #expect(run.isGoing)
        // Pressed again, there is one still.
        #expect(await run.start("codex login", in: registry) == false)
        #expect(run.session?.id == session.id)

        session.exit(at: .now)
        #expect(await task.value)
        // What it wrote stays to be read.
        #expect(!run.isGoing && run.session?.id == session.id)
    }

    @Test("One that failed is not taken for done")
    func fails() async throws {
        let run = ProviderCommandRun()
        let (task, session) = try await begin(run)
        session.state = .exited(code: 1)
        #expect(await task.value == false)
        #expect(run.session != nil)
    }

    @Test("Put away, it is ended, and nothing follows")
    func closed() async throws {
        let run = ProviderCommandRun()
        let (task, session) = try await begin(run)
        run.close()
        #expect(run.session == nil)
        #expect(await task.value == false)
        #expect(session.terminations == 1)
        #expect(await registry.allSessions().isEmpty)
    }
}
#endif
