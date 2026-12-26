import Foundation

/// Where a terminal's shell is in its life. A shell runs once: after it ended, its session only shows what it wrote.
nonisolated enum TerminalSessionState: Sendable, Equatable {

    /// No shell yet: nothing was made for it, or it is on its way.
    case idle
    case running(pid: Int32?)
    /// 128 and the signal's number when a signal ended it, as shells report it.
    case exited(code: Int32)
    /// The shell could not be started, or would not end, and why.
    case failed(String)

    var hasExited: Bool {
        switch self {
        case .idle, .running:   false
        case .exited, .failed:  true
        }
    }

    var exitCode: Int32? {
        if case .exited(let code) = self { code } else { nil }
    }

    /// Reads the status `waitpid` gives, which is not the exit code itself.
    init(waitStatus: Int32) {
        let signal = waitStatus & 0x7F
        self = .exited(code: signal == 0 ? (waitStatus >> 8) & 0xFF : 128 + signal)
    }
}
