#if os(macOS)
import Foundation

/// The runs of one command line agent, at most one for each session.
nonisolated struct CLIRuns: Sendable {

    private struct Run: Sendable {
        let id      : UUID
        let tool    : any CLIRunning
        var isStopped = false
    }

    private var runs: [String: Run] = [:]

    var all: [any CLIRunning] {
        runs.values.map(\.tool)
    }

    func current(for sessionID: String) -> (any CLIRunning)? {
        runs[sessionID]?.tool
    }

    mutating func begin(_ tool: any CLIRunning, for sessionID: String) -> UUID {
        let run = Run(id: UUID(), tool: tool)
        runs[sessionID] = run
        return run.id
    }

    /// Marks the session's run as stopped on request, so its end is not taken for a failure.
    mutating func markStopped(_ sessionID: String) -> (any CLIRunning)? {
        runs[sessionID]?.isStopped = true
        return runs[sessionID]?.tool
    }

    /// Forgets a run that is over and says whether it was stopped on request.
    mutating func end(_ id: UUID, for sessionID: String) -> Bool {
        guard runs[sessionID]?.id == id else { return true }

        return runs.removeValue(forKey: sessionID)?.isStopped ?? true
    }
}
#endif
