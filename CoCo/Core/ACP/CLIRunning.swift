import Foundation

/// A command line tool at work: its output as it comes, and a way to end it.
nonisolated protocol CLIRunning: Sendable {

    /// The lines it prints. Ends when the tool does, or as soon as it is told to stop.
    var lines: AsyncStream<Data> { get }

    /// Its exit status and what it wrote to standard error, once it is gone.
    func result() async -> (status: Int32, diagnostics: String)

    /// Ends the tool and whatever it started, and returns when it is really gone.
    func stop() async
}
