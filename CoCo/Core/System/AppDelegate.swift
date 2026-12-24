#if os(macOS)
import AppKit

/// Keeps the app open for as long as quitting needs to save and to end the agents, and no longer than `timeout`.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    /// What is to be done before the app goes, set once by `MyApp`.
    var beforeQuit: (() async -> Void)?
    var timeout   : Duration = .seconds(5)
    var reply     : (Bool) -> Void = { NSApplication.shared.reply(toApplicationShouldTerminate: $0) }

    private var isQuitting = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        InstallerImageCleanup.checkAndOfferCleanup()
        Task.detached(priority: .utility) { CLITemporaryFile.removeLeftovers() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let beforeQuit else { return .terminateNow }
        guard !isQuitting else { return .terminateLater }

        isQuitting = true
        Task {
            await beforeQuit()
            confirmQuit()
        }
        Task {
            try? await Task.sleep(for: timeout)
            confirmQuit()
        }
        return .terminateLater
    }

    /// A turn goes on without its window, which would otherwise take the app with it as it closes.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func confirmQuit() {
        guard isQuitting else { return }

        isQuitting = false
        reply(true)
    }
}
#endif
