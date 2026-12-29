#if os(macOS)
import Foundation

/// Does what Shortcuts and Spotlight ask for, the way the window itself does it. Built once, by `MyApp`.
@MainActor
final class AppIntentRouter {

    private let shell   : ShellModel
    /// How long the window is waited for: an intent that launched the app runs before it is there.
    private let patience: Duration

    init(shell: ShellModel, patience: Duration = .seconds(3)) {
        self.shell    = shell
        self.patience = patience
    }

    func newChat() async throws {
        try await showWorkspace()
        shell.startNewThread()
    }

    func show(_ mode: WorkspaceMode) async throws {
        try await showWorkspace()
        shell.go(to: mode)
    }

    func toggleDetails() async throws {
        try await showWorkspace()
        shell.showsDetails.toggle()
    }

    func searchFiles() async throws {
        try await show(.files)
        shell.sidebar.searchFocusRequest += 1
    }

    /// Settings open also before CoCo is set up, and on the pane they had without `tab`.
    func openSettings(_ tab: SettingsTab?) async {
        await waitForWindow()
        shell.services.requestedSettingsTab = tab
        shell.openSettingsWindow?()
    }

    /// Brings the main window forward, with the history read: what is done before would be undone by reading it.
    private func showWorkspace() async throws {
        await waitForWindow()
        shell.openMainWindow?()
        guard !shell.services.isOnboardingPresented, shell.onboarding.isCompleted else { throw AppIntentSetupError() }

        await shell.restore()
    }

    private func waitForWindow() async {
        let end = ContinuousClock.now + patience
        while shell.openMainWindow == nil, ContinuousClock.now < end {
            guard (try? await Task.sleep(for: .milliseconds(50))) != nil else { return }
        }
    }
}
#endif
