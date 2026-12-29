#if os(macOS)
import Darwin
import Foundation

/// The person's own shell: the one of their account, or `$SHELL`, or `/bin/zsh`, the first that can be run.
nonisolated struct LoginShellResolver: LoginShellResolving {

    static let fallback = URL(filePath: "/bin/zsh")

    private let candidates: [String?]

    init(
        accountShell    : String? = Self.accountShell(),
        environmentShell: String? = ProcessInfo.processInfo.environment["SHELL"]
    ) {
        candidates = [accountShell, environmentShell]
    }

    func resolve(override: URL?) -> LoginShell {
        let path = ([override?.path(percentEncoded: false)] + candidates)
            .compactMap { $0 }
            .first(where: Self.canRun)
        return LoginShell(executableURL: path.map { URL(filePath: $0) } ?? Self.fallback)
    }

    /// `pw_shell` of the account. `$SHELL` is only what the app was started with.
    static func accountShell() -> String? {
        var entry  = passwd()
        var found  : UnsafeMutablePointer<passwd>?
        var buffer = [CChar](repeating: 0, count: max(1024, sysconf(_SC_GETPW_R_SIZE_MAX)))
        guard getpwuid_r(getuid(), &entry, &buffer, buffer.count, &found) == 0, found != nil, let shell = entry.pw_shell else {
            return nil
        }
        // Points into `buffer`.
        return withExtendedLifetime(buffer) { String(cString: shell) }
    }

    private static func canRun(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return path.hasPrefix("/")
            && FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            && !isDirectory.boolValue
            && FileManager.default.isExecutableFile(atPath: path)
    }
}
#endif
