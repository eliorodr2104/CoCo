#if os(macOS)
import Foundation
import Observation

/// The terminal of a command box: one shell, which runs the command and ends with it.
@Observable
@MainActor
final class ProviderCommandRun {

    private(set) var session: (any TerminalSessionProtocol)?

    /// Told while its terminal is made.
    @ObservationIgnored
    private var isStarting = false

    @ObservationIgnored
    private var registry: TerminalRegistry?

    var isGoing: Bool { session.map { !$0.hasExited } ?? false }

    /// Runs `command` in the person's home folder and shell, and returns once it ended. True when it ended well, and by
    /// itself.
    func start(_ command: String, in registry: TerminalRegistry) async -> Bool {
        guard !isStarting, !isGoing else { return false }

        isStarting = true
        close()
        self.registry = registry
        let session = await registry.createSession(
            scope  : TerminalScope(threadID: UUID()),
            options: TerminalLaunchOptions(cwd: FileManager.default.homeDirectoryForCurrentUser),
            title  : command
        )
        isStarting   = false
        self.session = session
        // The shell goes with the command, and takes its exit code: that is how it is known to be over.
        session.sendCommand(command + "; exit", execute: true)
        for await hasExited in Observations({ [weak session] in session?.hasExited ?? true }) where hasExited { break }
        return self.session === session && session.exitCode == 0
    }

    /// Takes the terminal away, and ends what still runs in it.
    func close() {
        guard let session, let registry else { return }

        self.session = nil
        Task { await registry.removeAndTerminate(id: session.id) }
    }
}
#endif
