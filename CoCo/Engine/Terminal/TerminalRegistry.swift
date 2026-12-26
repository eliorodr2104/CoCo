#if os(macOS)
import Foundation
import Observation

/// Every terminal there is, by the chat it belongs to.
actor TerminalRegistry {

    private let engine           : any TerminalEngine
    private let maxExitedSessions: Int

    /// In the order they were made.
    private var sessions: [any TerminalSessionProtocol] = []
    /// No longer listed, and still ending. Whoever waits for the end waits for these too.
    private var ending  : [UUID: any TerminalSessionProtocol] = [:]
    /// One for each of `sessions`, which waits for its end.
    private var watches : [UUID: Task<Void, Never>] = [:]

    /// How many calls to `shutdownAll()` go on. Nothing is let in meanwhile.
    private var shutdowns      = 0
    /// How many there were, for what was asked for before one and is only made after it.
    private var shutdownsSoFar = 0
    /// Those the last `shutdownAll()` could not end in the time they had. The others are known to be gone.
    private(set) var stuckSessions: Set<UUID> = []

    /// Told of each shell that ended, by itself or because its terminal was closed, and of none that a shutdown ends.
    private var onEnd: (@Sendable () -> Void)?

    var isShuttingDown: Bool { shutdowns > 0 }

    /// `maxExitedSessions` is how many terminals whose shell ended are kept to be read, over all chats.
    init(
        engine           : any TerminalEngine,
        maxExitedSessions: Int = 8
    ) {
        self.engine            = engine
        self.maxExitedSessions = max(0, maxExitedSessions)
    }

    deinit {
        watches.values.forEach { $0.cancel() }
    }

    func setOnEnd(_ onEnd: (@Sendable () -> Void)?) {
        self.onEnd = onEnd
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

    /// Adds a terminal that starts when it is asked to. One asked for before a `shutdownAll()` is over is not added, and
    /// never starts: the caller gets it already ended.
    @discardableResult
    func createSession(
        scope  : TerminalScope,
        options: TerminalLaunchOptions,
        title  : String? = nil
    ) async -> any TerminalSessionProtocol {
        let isLate  = isShuttingDown
        let before  = shutdownsSoFar
        let session = await engine.makeSession(scope: scope, options: options, title: title)
        guard !isLate, before == shutdownsSoFar else {
            await session.terminate()
            return session
        }
        sessions.append(session)
        watches[session.id] = Task { [weak self, weak session] in
            for await hasExited in Observations({ @MainActor [weak session] in session?.hasExited ?? true }) where hasExited {
                await self?.noteExit()
                return
            }
        }
        await pruneExited()
        return session
    }

    func removeAndTerminate(id: UUID) async {
        await terminate { $0.id == id }
    }

    func terminateSessions(for scope: TerminalScope) async {
        await terminate { $0.scope == scope }
    }

    /// Ends every terminal, those included that were already ending, and returns when all are gone or are among
    /// `stuckSessions`. What is asked for meanwhile does not start, then or later. The registry can be used again after
    /// it, as when a restart is called off.
    func shutdownAll() async {
        if !isShuttingDown { stuckSessions = [] }
        shutdowns      += 1
        shutdownsSoFar += 1
        defer { shutdowns -= 1 }

        while !sessions.isEmpty || !ending.isEmpty {
            await terminate { _ in true }
        }
    }

    private func terminate(where matches: (any TerminalSessionProtocol) -> Bool) async {
        for session in sessions where matches(session) {
            ending[session.id] = session
            watches.removeValue(forKey: session.id)?.cancel()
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
            if isShuttingDown, await session.isStuck {
                stuckSessions.insert(session.id)
            }
        }
        if !matching.isEmpty, !isShuttingDown { onEnd?() }
    }

    private func noteExit() async {
        onEnd?()
        await pruneExited()
    }

    /// Those that ended longest ago make room, and never one that runs, or that waits to. One on screen goes after those
    /// that are not.
    private func pruneExited() async {
        var exited: [(id: UUID, isShown: Bool, date: Date)] = []
        for session in sessions {
            if let (isShown, date) = await Self.end(of: session) {
                exited.append((session.id, isShown, date))
            }
        }
        guard exited.count > maxExitedSessions else { return }

        let oldest = Set(
            exited
                .sorted { $0.isShown == $1.isShown ? $0.date < $1.date : !$0.isShown }
                .prefix(exited.count - maxExitedSessions)
                .map(\.id)
        )
        // Another end may have made the same room meanwhile.
        .intersection(sessions.map(\.id))
        await terminate { oldest.contains($0.id) }
    }

    @MainActor
    private static func end(of session: any TerminalSessionProtocol) -> (isShown: Bool, date: Date)? {
        session.exitedAt.map { (session.isAttached, $0) }
    }
}
#endif
