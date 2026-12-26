#if os(macOS)
import Darwin

/// Tells when a shell that just started reads its line, looked at once every `tick`.
///
/// Typed any earlier, a command shows twice, is cut at 1024 bytes, or answers what the start-up files ask: "update? [y/N]"
/// takes the first letter, and the rest of the line runs. A shell that takes pastes says so when it reads its line and
/// at no other time, so that is waited for. The others are known by how their line editor leaves the terminal, which no
/// plain `read` does.
///
/// Only `fish` cannot be told apart: its `read` says all that its prompt does. It takes the whole paste as the answer,
/// so the command is lost there and no part of it runs.
nonisolated struct ShellReadiness: Sendable {

    enum Verdict: Sendable {

        case wait
        case ready
        /// It has been asking for something else all this time.
        case hopeless
    }

    static let tick: Duration = .milliseconds(20)
    /// A minute, for the slow start-up of some and for the person to answer.
    static let limit          = 3000
    /// How many ticks a line editor has to say it takes pastes.
    private static let editingTicks = 10
    /// How many ticks a shell without a line editor has to start, before it is typed ahead for as a person would.
    private static let plainTicks   = 150
    /// Those that edit their own line, so that the terminal doing it means they do not read it yet.
    private static let editors: Set = ["fish", "zsh", "bash", "ksh", "tcsh", "csh"]

    private let shell  : String
    private var ticks   = 0
    private var editing = 0

    /// `shell` is its name, as in `LoginShell`.
    init(shell: String) {
        self.shell = shell
    }

    mutating func check(
        _ modes    : termios,
        takesPastes: Bool
    ) -> Verdict {
        ticks += 1
        if takesPastes { return .ready }

        let isPlain = modes.c_lflag & tcflag_t(ICANON) != 0
        editing     = Self.isLineEditor(modes) ? editing + 1 : 0
        // It always takes pastes in the end.
        if shell != "fish", editing > Self.editingTicks { return .ready }
        // Not while what is typed is kept hidden, which is a password.
        if isPlain, !Self.editors.contains(shell), ticks > Self.plainTicks, modes.c_lflag & tcflag_t(ECHO) != 0 { return .ready }

        return ticks < Self.limit ? .wait : .hopeless
    }

    /// Every editor shows what is typed itself, key by key, and tells Return from a line feed: it has them left as they
    /// are, or swapped as `zsh` does. Reading one key, hidden or not, does none of the last.
    private static func isLineEditor(_ modes: termios) -> Bool {
        modes.c_lflag & tcflag_t(ICANON | ECHO) == 0
            && (modes.c_iflag & tcflag_t(ICRNL) == 0 || modes.c_iflag & tcflag_t(INLCR) != 0)
    }
}
#endif
