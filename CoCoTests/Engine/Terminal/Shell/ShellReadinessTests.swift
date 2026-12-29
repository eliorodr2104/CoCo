import Darwin
import Testing
@testable import CoCo

@Suite("When a shell reads its line")
struct ShellReadinessTests {

    /// The modes each leaves the terminal in, as measured with the shells of macOS 27.
    private static let editing = modes(local: 0, input: 0)
    private static let zle     = modes(local: 0, input: ICRNL | INLCR)
    private static let key     = modes(local: ECHO, input: ICRNL)
    private static let secret  = modes(local: 0, input: ICRNL)
    private static let plain   = modes(local: ICANON | ECHO, input: ICRNL)
    private static let hidden  = modes(local: ICANON, input: ICRNL)

    private static func modes(local: Int32, input: Int32) -> termios {
        var modes = termios()
        modes.c_lflag = tcflag_t(local)
        modes.c_iflag = tcflag_t(input)
        return modes
    }

    /// The first verdict that is not to wait, and after how many ticks.
    private func outcome(_ shell: String, _ modes: termios) -> (ShellReadiness.Verdict, Int) {
        var readiness = ShellReadiness(shell: shell)
        for tick in 1 ... ShellReadiness.limit {
            let verdict = readiness.check(modes, takesPastes: false)
            if verdict != .wait { return (verdict, tick) }
        }
        return (.wait, 0)
    }

    @Test("A shell that takes pastes reads its line", arguments: ["zsh", "fish", "bash", "nu"])
    func pastes(_ shell: String) {
        var readiness = ShellReadiness(shell: shell)
        #expect(readiness.check(Self.key, takesPastes: false) == .wait)
        #expect(readiness.check(Self.editing, takesPastes: true) == .ready)
    }

    @Test("A question of the start-up files is never the shell's line, however long it waits", arguments: ["zsh", "fish", "bash", "sh", "dash"])
    func questions(_ shell: String) {
        #expect(outcome(shell, Self.key) == (.hopeless, ShellReadiness.limit))
        #expect(outcome(shell, Self.secret) == (.hopeless, ShellReadiness.limit))
        #expect(outcome(shell, Self.hidden) == (.hopeless, ShellReadiness.limit))
    }

    @Test("A line editor that takes no pastes is known by what it does to the terminal")
    func editors() {
        #expect(outcome("bash", Self.editing).0 == .ready)
        #expect(outcome("sh", Self.editing).0 == .ready)
        #expect(outcome("zsh", Self.zle).0 == .ready)
        // It takes pastes a moment later.
        #expect(outcome("fish", Self.editing).0 == .hopeless)
    }

    @Test("Only a shell with no line editor is typed ahead for", arguments: ["dash": true, "sh": true, "zsh": false, "bash": false, "fish": false])
    func typeahead(_ shell: String, _ isReady: Bool) {
        #expect((outcome(shell, Self.plain).0 == .ready) == isReady)
    }
}
