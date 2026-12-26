#if os(macOS)
import Foundation

/// Terminals drawn by SwiftTerm.
nonisolated struct SwiftTermEngine: TerminalEngine {

    let resolver: any LoginShellResolving
    /// How long a shell has to end before it is killed.
    let grace   : Duration

    init(
        resolver: any LoginShellResolving = LoginShellResolver(),
        grace   : Duration = .seconds(1.5)
    ) {
        self.resolver = resolver
        self.grace    = grace
    }

    @MainActor
    func makeSession(
        scope  : TerminalScope,
        options: TerminalLaunchOptions,
        title  : String?
    ) -> any TerminalSessionProtocol {
        SwiftTermSession(scope: scope, options: options, title: title, resolver: resolver, grace: grace)
    }
}
#endif
