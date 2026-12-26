#if os(macOS)
import Foundation
@testable import CoCo

/// Real shells in the bench's empty home.
nonisolated struct BenchTerminalEngine: TerminalEngine {

    let home: URL
    var shell = "/bin/sh"

    @MainActor
    func makeSession(
        scope  : TerminalScope,
        options: TerminalLaunchOptions,
        title  : String?
    ) -> any TerminalSessionProtocol {
        var options = options
        options.environmentOverrides = ["HOME": home.path(percentEncoded: false)]
        options.shellOverride        = URL(filePath: shell)
        return SwiftTermSession(scope: scope, options: options, title: title, resolver: LoginShellResolver(), grace: .milliseconds(300))
    }
}
#endif
