#if os(macOS)
import AppKit

/// Keeps the app open for as long as quitting needs to save and to end the agents, and no longer than `timeout`.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    /// Whether the person still wants to quit, told of what it would end. Set once by `MyApp`.
    var confirmsQuit: () -> Bool = { true }
    /// What is to be done before the app goes, set once by `MyApp`.
    var beforeQuit: (() async -> Void)?
    /// What waits for the app to be up, set once by `MyApp`.
    var afterLaunch: (() -> Void)?
    var timeout   : Duration = .seconds(5)
    var reply     : (Bool) -> Void = { NSApplication.shared.reply(toApplicationShouldTerminate: $0) }

    private var isQuitting = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        InstallerImageCleanup.checkAndOfferCleanup()
        Task.detached(priority: .utility) { CLITemporaryFile.removeLeftovers() }
        afterLaunch?()
    }

    /// Saves and ends the agents as quitting does, in no more time, for a restart that is about to ask to quit. Quitting
    /// does it once more, with little left to do.
    func prepareToRestart() async {
        guard let beforeQuit else { return }

        await withCheckedContinuation { continuation in
            var waiting: CheckedContinuation<Void, Never>? = continuation
            func goOn() {
                waiting?.resume()
                waiting = nil
            }
            Task {
                await beforeQuit()
                goOn()
            }
            Task {
                try? await Task.sleep(for: timeout)
                goOn()
            }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isQuitting else { return .terminateLater }
        guard confirmsQuit() else { return .terminateCancel }
        guard let beforeQuit else { return .terminateNow }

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
