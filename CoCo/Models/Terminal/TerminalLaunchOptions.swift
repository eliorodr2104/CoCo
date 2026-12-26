import Foundation

/// What a terminal starts with.
nonisolated struct TerminalLaunchOptions: Sendable, Equatable {

    static let defaultScrollbackLines = 20_000

    var cwd                 : URL
    /// Typed into the login shell once it can read it, so the person keeps the shell after it.
    var initialCommand      : String?
    var environmentOverrides: [String: String]
    var scrollbackLines     : Int
    var shellOverride       : URL?

    init(
        cwd                 : URL,
        initialCommand      : String? = nil,
        environmentOverrides: [String: String] = [:],
        scrollbackLines     : Int = defaultScrollbackLines,
        shellOverride       : URL? = nil
    ) {
        self.cwd                  = cwd
        self.initialCommand       = initialCommand
        self.environmentOverrides = environmentOverrides
        self.scrollbackLines      = scrollbackLines
        self.shellOverride        = shellOverride
    }
}
