import Darwin
import Foundation
import Testing
@testable import CoCo

@Suite("Login shell")
struct LoginShellResolverTests {

    @Test("The account's shell is the one the system has for it")
    func accountShell() throws {
        let shell = try #require(LoginShellResolver.accountShell())
        #expect(shell == String(cString: getpwuid(getuid()).pointee.pw_shell))
        #expect(LoginShellResolver().resolve(override: nil).path == shell)
    }

    @Test("The first that can be run is taken: the override, the account's, $SHELL, zsh")
    func order() {
        let both = LoginShellResolver(accountShell: "/bin/bash", environmentShell: "/bin/sh")
        #expect(both.resolve(override: URL(filePath: "/bin/zsh")).path == "/bin/zsh")
        #expect(both.resolve(override: nil).path == "/bin/bash")
        #expect(LoginShellResolver(accountShell: nil, environmentShell: "/bin/sh").resolve(override: nil).path == "/bin/sh")
        #expect(LoginShellResolver(accountShell: nil, environmentShell: nil).resolve(override: nil).path == "/bin/zsh")
    }

    @Test("What cannot be run is passed over", arguments: ["/nowhere/fish", "/etc/hosts", "/bin", "zsh", ""])
    func unusable(_ path: String) {
        #expect(LoginShellResolver(accountShell: path, environmentShell: "/bin/sh").resolve(override: nil).path == "/bin/sh")
        #expect(LoginShellResolver(accountShell: path, environmentShell: path).resolve(override: URL(filePath: "/nowhere")).path == "/bin/zsh")
    }

    @Test("A dash before its name makes it a login shell")
    func execName() {
        #expect(LoginShell(executableURL: URL(filePath: "/opt/homebrew/bin/fish")).execName == "-fish")
    }
}
