#if os(macOS)
import Foundation

/// Every terminal there is, by the chat it belongs to.
actor TerminalRegistry {

    private let engine           : any TerminalEngine
    private let maxExitedSessions: Int

    /// In the order they were made.
    private var sessions: [any TerminalSessionProtocol] = []
    /// No longer listed, and still ending. Whoever waits for the end waits for these too.
    private var ending  : [UUID: any TerminalSessionProtocol] = [:]

    /// `maxExitedSessions` is how many terminals whose shell ended are kept to be read, over all chats.
    init(
        engine           : any TerminalEngine,
        maxExitedSessions: Int = 8
    ) {
        self.engine            = engine
        self.maxExitedSessions = max(0, maxExitedSessions)
    }

    func sessions(for scope: TerminalScope) -> [any TerminalSessionProtocol] {
        sessions.filter { $0.scope == scope }
    }

    func allSessions() -> [any TerminalSessionProtocol] {
        sessions
    }

    func session(id: UUID) -> (any TerminalSessionProtocol)? {
        sessions.first { $0.id == id }
    }

    /// Adds a terminal that starts when it is asked to. Those that ended longest ago make room, and never one that
    /// runs, or that waits to.
    @discardableResult
    func createSession(
        scope  : TerminalScope,
        options: TerminalLaunchOptions,
        title  : String? = nil
    ) async -> any TerminalSessionProtocol {
        let session = await engine.makeSession(scope: scope, options: options, title: title)
        sessions.append(session)
        await pruneExited()
        return session
    }

    func removeAndTerminate(id: UUID) async {
        await terminate { $0.id == id }
    }

    func terminateSessions(for scope: TerminalScope) async {
        await terminate { $0.scope == scope }
    }

    /// Ends every terminal and returns when all are gone, those included that were already ending or that are added
    /// meanwhile. The registry can be used again after it, as when a restart is called off.
    func shutdownAll() async {
        while !sessions.isEmpty || !ending.isEmpty {
            await terminate { _ in true }
        }
    }

    private func terminate(where matches: (any TerminalSessionProtocol) -> Bool) async {
        for session in sessions where matches(session) {
            ending[session.id] = session
        }
        sessions.removeAll(where: matches)

        let matching = ending.values.filter(matches)
        await withTaskGroup(of: Void.self) { group in
            for session in matching {
                group.addTask { await session.terminate() }
            }
        }
        for session in matching {
            ending[session.id] = nil
        }
    }

    private func pruneExited() async {
        var exited: [(id: UUID, date: Date)] = []
        for session in sessions {
            if let date = await session.exitedAt {
                exited.append((session.id, date))
            }
        }
        guard exited.count > maxExitedSessions else { return }

        let oldest = Set(exited.sorted { $0.date < $1.date }.prefix(exited.count - maxExitedSessions).map(\.id))
        await terminate { oldest.contains($0.id) }
    }
}
#endif
