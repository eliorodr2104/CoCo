import Foundation
import Testing
@testable import CoCo

@Suite("Terminal environment")
struct TerminalEnvironmentTests {

    private let zsh = LoginShell(executableURL: URL(filePath: "/bin/zsh"))

    @Test("Only what a shell needs goes from the app into it")
    func inherited() {
        let variables = TerminalEnvironment.variables(for: zsh, inheriting: [
            "HOME": "/Users/x", "LC_CTYPE": "UTF-8", "DYLD_INSERT_LIBRARIES": "/x", "XCTestConfigurationFilePath": "/x",
            "TERM": "dumb", "SHELL": "/bin/sh",
        ])
        #expect(variables == [
            "HOME": "/Users/x", "LC_CTYPE": "UTF-8", "LANG": "en_US.UTF-8", "SHELL": "/bin/zsh",
            "TERM": "xterm-256color", "COLORTERM": "truecolor",
        ])
    }

    @Test("A language already set stays, and overrides win")
    func overrides() {
        let variables = TerminalEnvironment.variables(
            for: zsh, overrides: ["TERM": "vt100", "MINE": "1"], inheriting: ["LANG": "es_ES.UTF-8"]
        )
        #expect(variables["LANG"] == "es_ES.UTF-8")
        #expect(variables["TERM"] == "vt100")
        #expect(variables["MINE"] == "1")
    }
}
