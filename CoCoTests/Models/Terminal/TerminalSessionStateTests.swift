import Darwin
import Testing
@testable import CoCo

@Suite("Terminal session state")
struct TerminalSessionStateTests {

    @Test("A wait status is read as a shell reports it", arguments: [
        (0, 0), (3 << 8, 3), (127 << 8, 127), (SIGTERM, 143), (SIGKILL, 137), (SIGABRT | 0x80, 134),
    ] as [(Int32, Int32)])
    func waitStatus(_ status: Int32, _ code: Int32) {
        #expect(TerminalSessionState(waitStatus: status) == .exited(code: code))
    }

    @Test("Only what ran and stopped, or never could, has exited")
    func hasExited() {
        #expect(!TerminalSessionState.idle.hasExited)
        #expect(!TerminalSessionState.running(pid: 1).hasExited)
        #expect(TerminalSessionState.exited(code: 0).hasExited)
        #expect(TerminalSessionState.failed("no").hasExited)
        #expect(TerminalSessionState.failed("no").exitCode == nil)
    }
}
