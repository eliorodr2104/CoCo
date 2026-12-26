#if DEBUG && os(macOS)
import Foundation

extension ShellModel {

    /// Only looks at the folder, and runs in `fish`, `zsh` and `bash` alike.
    static let sampleCommand = TerminalCommandSuggestion(
        label  : "Terminal check",
        command: "echo \"CoCo terminal ready\" && lsd 2>/dev/null || ls -la"
    )

    /// A real terminal of the open chat, for the Debug menu: on the card with a command, or in `Details` to type in. It
    /// is in the project's folder, or in a temporary one without a project.
    func openSampleTerminal(inDetails: Bool) {
        // The made-up chat has no terminals. It goes first, and takes along only the `Details` that came with it.
        if inDetails { hasSampleDetails = false }
        services.debugPreview.showsShowcase = false

        let scope  = terminalScope
        let folder = scope.workspaceURL ?? FileManager.default.temporaryDirectory
        Task {
            if inDetails {
                showsDetails = true
                await terminals.openNewTerminal(scope: scope, cwd: folder)
            } else {
                await terminals.runCommand(Self.sampleCommand, scope: scope, cwd: folder)
            }
        }
    }
}
#endif
