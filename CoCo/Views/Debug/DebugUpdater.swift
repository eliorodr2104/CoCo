#if DEBUG && os(macOS)
import Foundation

/// A new version that is not there. Debug builds have this in place of Sparkle, so they never go to the network and
/// never replace themselves: it goes through a whole update, and the window comes back where the app would restart.
@MainActor
final class DebugUpdater: SoftwareUpdating {

    private static let size: Int64 = 9_400_000
    private static let notes = [
        "Live Plan: see each step as the agent takes it",
        "Question Cards: answer an agent in the chat",
        "/ Commands: find the agent’s own commands",
        "Permission Picker: decide what an agent may do",
        "API Profiles: use your own server",
    ]

    var onEvent: ((UpdateEvent) -> Void)?

    private(set) var lastCheck: Date?

    private var script : Task<Void, Never>?
    private var isReady = false

    func start() throws(UpdateError) {}

    func check() {
        isReady   = false
        lastCheck = .now
        onEvent?(.checking)
        play {
            try await Task.sleep(for: .seconds(0.9))
            self.onEvent?(.found(version: "0.0.3", notes: Self.notes, size: Self.size))
        }
    }

    func proceed() {
        if isReady {
            play {
                try await Task.sleep(for: .seconds(1))
                self.onEvent?(.ended)
            }
            return
        }
        onEvent?(.downloadStarted)
        onEvent?(.downloadExpects(Self.size))
        play {
            let pieces: Int64 = 60
            for _ in 0..<pieces {
                try await Task.sleep(for: .milliseconds(55))
                self.onEvent?(.downloadReceived(Self.size / pieces + 1))
            }
            try await Task.sleep(for: .seconds(0.25))
            self.onEvent?(.verifying)
            try await Task.sleep(for: .seconds(2.2))
            self.isReady = true
            self.onEvent?(.ready)
        }
    }

    func cancel() {
        script?.cancel()
        onEvent?(.ended)
    }

    private func play(_ steps: @escaping @MainActor () async throws -> Void) {
        script?.cancel()
        script = Task { try? await steps() }
    }
}
#endif
