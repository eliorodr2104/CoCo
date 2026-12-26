#if os(macOS)
import Foundation

extension TerminalSessionProtocol {

    /// The folder it was started in, when its chat's project has another one by now.
    func origin(apartFrom scope: TerminalScope) -> URL? {
        self.scope.workspaceURL == scope.workspaceURL ? nil : self.scope.workspaceURL
    }
}
#endif
