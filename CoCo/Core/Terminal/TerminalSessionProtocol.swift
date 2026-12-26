#if os(macOS)
import AppKit
import Observation
import SwiftUI

/// One terminal: a shell, what it wrote, and the one view that shows it. Views observe it directly.
@MainActor
protocol TerminalSessionProtocol: AnyObject, Observable, Sendable {

    nonisolated var id   : UUID { get }
    nonisolated var scope: TerminalScope { get }

    var title        : String { get }
    /// Where the shell is, for the shells that report it (`fish` does, a plain `zsh` does not), or where it started.
    var cwd          : URL { get }
    var state        : TerminalSessionState { get }
    /// When the shell ended by itself or could not start.
    var exitedAt     : Date? { get }
    /// Whether the view is lent to a host.
    var isAttached   : Bool { get }
    /// Whether what is typed reaches a shell.
    var isInteractive: Bool { get }
    /// Whether `terminate()` gave up on something that did not end in the time it had.
    var isStuck      : Bool { get }

    /// Starts the shell the first time, and does nothing after that or once `terminate()` was called. The shell is up, or
    /// the session has failed, a moment later.
    func startIfNeeded()

    /// Puts `command` on the shell's line, starting the shell if needed, and runs it when `execute` says so. Before the
    /// shell reads its first line it waits. After that it goes to whatever has the terminal.
    func sendCommand(
        _ command: String,
        execute  : Bool
    )

    /// Types Control-C, and forgets the commands that wait for the shell, which would run right after it.
    func sendInterrupt()

    func applyTheme(
        _ theme   : CoCoTheme,
        appearance: ColorScheme
    )

    /// The session's only view, made the first time. Whoever adds it takes it from where it was, and the shell does
    /// not notice more than a new size.
    func attachHostView() -> NSView

    /// Takes the view out of its window. The shell goes on and its output is kept.
    func detachHostView()

    /// Ends the shell and everything started in it, and returns when they are gone, or when `isStuck`. Can be called again
    /// at any time.
    func terminate() async
}

extension TerminalSessionProtocol {

    var hasExited: Bool { state.hasExited }
    var exitCode : Int32? { state.exitCode }
    var isStuck  : Bool { false }
}
#endif
