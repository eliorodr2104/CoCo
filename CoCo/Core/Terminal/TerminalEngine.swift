#if os(macOS)
import Foundation

/// Makes terminal sessions. Making one starts nothing: the shell, its pseudo-terminal and its view come with
/// `startIfNeeded()` or `attachHostView()`.
nonisolated protocol TerminalEngine: Sendable {

    /// `title` is kept for good; without one the session goes by what its shell reports.
    @MainActor
    func makeSession(
        scope  : TerminalScope,
        options: TerminalLaunchOptions,
        title  : String?
    ) -> any TerminalSessionProtocol
}
#endif
