import Testing
@testable import CoCo

@Suite("Terminal keystrokes")
struct TerminalKeystrokesTests {

    @Test("Return runs a command, inside a paste or not")
    func execute() {
        #expect(TerminalKeystrokes.typing("ls -l\n", execute: true, isBracketed: false) == "ls -l\r")
        #expect(TerminalKeystrokes.typing("ls -l", execute: true, isBracketed: true) == "\u{1B}[200~ls -l\u{1B}[201~\r")
        #expect(TerminalKeystrokes.typing("a\r\nb", execute: true, isBracketed: false) == "a\rb\r")
    }

    @Test("A command that is not to be run cannot run itself")
    func noExecute() {
        #expect(TerminalKeystrokes.typing("rm x\nrm y\r", execute: false, isBracketed: false) == "rm x rm y")
        #expect(TerminalKeystrokes.typing("rm x\n", execute: false, isBracketed: true) == "\u{1B}[200~rm x\u{1B}[201~")
    }

    @Test("Nor can it end the paste early or send a control key")
    func controls() {
        let command = "echo \u{1B}[201~\u{3}\u{9B}é\u{7F}"
        #expect(TerminalKeystrokes.typing(command, execute: false, isBracketed: true) == "\u{1B}[200~echo [201~é\u{1B}[201~")
    }
}
