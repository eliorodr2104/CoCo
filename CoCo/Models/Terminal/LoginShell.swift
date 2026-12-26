import Foundation

/// A shell to run, and the name that makes it a login shell.
nonisolated struct LoginShell: Sendable, Equatable {

    let executableURL: URL

    /// `argv[0]`. A dash before the name asks for a login shell in `fish`, `zsh`, `bash`, `sh` and `tcsh` alike, which
    /// no flag does.
    var execName: String { "-\(name)" }
    var name    : String { executableURL.lastPathComponent }
    var path    : String { executableURL.path(percentEncoded: false) }
}
