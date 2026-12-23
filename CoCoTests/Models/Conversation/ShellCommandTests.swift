import Foundation
import Testing
@testable import CoCo

struct ShellCommandTests {

    @Test("A chain is written a part per line, and long parts fold at their flags")
    func formatting() {
        #expect(ShellCommand("mkdir -p a && swift build | tail -n 3").formatted == "mkdir -p a\n  && swift build\n  | tail -n 3")
        #expect(ShellCommand("git status").formatted == "git status")

        let long = ShellCommand("xcodebuild test -project CoCo.xcodeproj -scheme CoCo -destination 'platform=macOS' -quiet").formatted
        #expect(long == "xcodebuild test -project CoCo.xcodeproj -scheme CoCo\n    -destination 'platform=macOS' -quiet")
    }

    @Test("Nothing is cut inside quotes, and a script that cannot be cut stays whole", arguments: [
        "git commit -m \"a && b | c\"", "echo 'x; y'", "for f in *; do echo $f; done", "cat <<EOF\na && b\nEOF", "echo \"open && quote",
        "swift build # it's fine && ok", "echo $(a | b)",
    ])
    func whole(command: String) {
        #expect(ShellCommand(command).parts.count == 1)
        #expect(ShellCommand(command).formatted == command)
    }

    @Test("What runs everything through a shell shows what it runs")
    func unwrapping() {
        #expect(ShellCommand("/bin/zsh -lc 'git status && ls'").line == "git status && ls")
        #expect(ShellCommand("bash -lc \"echo \\\"hi\\\"\"").line == "echo \"hi\"")
        #expect(ShellCommand("zsh -lc 'a' 'b'").line == "zsh -lc 'a' 'b'")
    }

    @Test("A command is called by what matters in it", arguments: [
        ("cd app && swift test --filter A | tail", "swift test"), ("git -C /x log --oneline", "git log"),
        ("git add -A && git commit -m x", "git commit"), ("FOO=1 /usr/bin/xcodebuild -list", "xcodebuild"), ("ls -la", "ls"),
    ])
    func titles(command: String, title: String) {
        #expect(ShellCommand(command).title == title)
    }

    @Test("Every Git call is found, past the options before it")
    func git() {
        #expect(ShellCommand("cd a && git -C b --no-pager diff --stat && git status").gitCalls == [["diff", "--stat"], ["status"]])
        #expect(ShellCommand("echo git status").gitCalls.isEmpty)
    }

    @Test("The folder a Git call ran in is found when it is written", arguments: [
        ("git commit -m x", "/work"),
        ("cd /a/b && git push", "/a/b"),
        ("cd 'sub dir' && git add . && git commit -m x", "/work/sub dir"),
        ("git -C ../other status", "/other"),
        ("git push && cd /tmp", "/work"),
        ("cd $HOME && git push", nil),
        ("swift build", nil),
    ] as [(String, String?)])
    func gitDirectory(command: String, folder: String?) {
        #expect(ShellCommand(command).gitDirectory(from: URL(filePath: "/work"))?.path == folder)
    }
}
