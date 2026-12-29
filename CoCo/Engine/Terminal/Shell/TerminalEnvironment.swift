import Foundation

/// The environment of a terminal's shell.
nonisolated enum TerminalEnvironment {

    /// All that goes from the app into a shell. The rest is the app's own: what Xcode, a test run or the terminal it was
    /// started from left there. A login shell sets up its own, `PATH` included.
    private static let inherited: Set = [
        "HOME", "USER", "LOGNAME", "PATH", "TMPDIR", "SSH_AUTH_SOCK", "LANG", "__CF_USER_TEXT_ENCODING",
    ]

    static func variables(
        for shell: LoginShell,
        overrides: [String: String] = [:],
        inheriting environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        var variables = environment.filter { inherited.contains($0.key) || $0.key.hasPrefix("LC_") }
        if variables["LANG", default: ""].isEmpty {
            variables["LANG"] = "en_US.UTF-8"
        }
        variables["SHELL"]     = shell.path
        variables["TERM"]      = "xterm-256color"
        variables["COLORTERM"] = "truecolor"
        return variables.merging(overrides) { _, override in override }
    }
}
