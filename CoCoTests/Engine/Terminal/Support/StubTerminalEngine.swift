import Foundation
@testable import CoCo

nonisolated struct StubTerminalEngine: TerminalEngine {

    /// Called while a session is made.
    var onMake: (@MainActor @Sendable () -> Void)?

    @MainActor
    func makeSession(
        scope  : TerminalScope,
        options: TerminalLaunchOptions,
        title  : String?
    ) -> any TerminalSessionProtocol {
        onMake?()
        return StubTerminalSession(scope: scope, cwd: options.cwd, title: title)
    }
}
