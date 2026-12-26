import Foundation
@testable import CoCo

nonisolated struct StubTerminalEngine: TerminalEngine {

    @MainActor
    func makeSession(
        scope  : TerminalScope,
        options: TerminalLaunchOptions,
        title  : String?
    ) -> any TerminalSessionProtocol {
        StubTerminalSession(scope: scope, cwd: options.cwd, title: title)
    }
}
