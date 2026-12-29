#if os(macOS)
import Darwin
import Foundation

/// Ends the command line tools CoCo runs.
nonisolated enum CLIProcess {

    /// Ends `process` and its whole group, and returns when it is gone; `waiter` finishes with its exit.
    ///
    /// Asks first, so the tool can end its own work and save its session, and insists when it takes too long. `Process`
    /// puts the tool at the head of its own group, which is signalled whole.
    static func end(
        _ process: Process,
        waiter   : Task<Int32, Never>
    ) async {
        let group = process.processIdentifier
        let escalation = Task.detached {
            for signal in [SIGINT, SIGTERM, SIGKILL] {
                guard process.isRunning else { return }

                kill(-group, signal)
                try await Task.sleep(for: .seconds(1.5))
            }
        }
        _ = await waiter.value
        escalation.cancel()
        // What the tool started can outlive it.
        kill(-group, SIGKILL)
    }
}
#endif
