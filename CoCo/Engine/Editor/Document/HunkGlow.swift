#if os(macOS)
import Foundation
import Observation

/// Which of the lines others wrote still shine, and so who seems to be at the file now.
///
/// They do for a few seconds from when the person can see them, and fade. What is in a tab nobody looks at waits for
/// that, and costs nothing meanwhile: there is a task only while something is about to go out.
@Observable
@MainActor
final class HunkGlow {

    /// Of one change.
    struct Light: Hashable {
        /// The agent that made it; nil when that is not known.
        let provider: ModelProvider?
        /// They count up.
        let number  : Int
        /// It is going out.
        fileprivate(set) var isFading = false
    }

    nonisolated static let hold: Duration = .seconds(4)
    nonisolated static let fade: Duration = .milliseconds(1_200)

    private(set) var lights: [EditorHunk.ID: Light] = [:]

    /// Whether the text is on screen.
    @ObservationIgnored
    var isInSight = false {
        didSet {
            if isInSight, !oldValue { countDown(Set(lights.keys)) }
        }
    }

    /// Hears that something shines or fades, or no longer does. That can be in the middle of an edit.
    @ObservationIgnored
    var onChange: () -> Void = {}

    /// What goes out together, and what waits for that.
    @ObservationIgnored
    private var batches: [(hunks: Set<EditorHunk.ID>, task: Task<Void, Never>)] = []

    @ObservationIgnored
    private var count = 0

    private let sleep        : (Duration) async -> Void
    private let reducesMotion: () -> Bool

    init(
        sleep        : @escaping (Duration) async -> Void = { try? await Task.sleep(for: $0) },
        reducesMotion: (() -> Bool)? = nil
    ) {
        self.sleep         = sleep
        self.reducesMotion = reducesMotion ?? { MotionPreferences.reducesMotion }
    }

    isolated deinit {
        for batch in batches { batch.task.cancel() }
    }

    /// Nothing is waited for.
    var isIdle: Bool { batches.isEmpty }

    /// The last one lit.
    var latest: Light? { lights.values.max { $0.number < $1.number } }

    func light(_ hunks: [EditorHunk]) {
        guard !hunks.isEmpty else { return }

        count += 1
        for hunk in hunks { lights[hunk.id] = Light(provider: hunk.provider, number: count) }
        if isInSight { countDown(Set(hunks.map(\.id))) }
        onChange()
    }

    /// Has some go out at once.
    func putOut(_ hunks: Set<EditorHunk.ID>) {
        guard lights.keys.contains(where: hunks.contains) else { return }

        lights = lights.filter { !hunks.contains($0.key) }
        for index in batches.indices.reversed() {
            batches[index].hunks.subtract(hunks)
            guard batches[index].hunks.isEmpty else { continue }

            batches.remove(at: index).task.cancel()
        }
        onChange()
    }

    private func countDown(_ hunks: Set<EditorHunk.ID>) {
        guard !hunks.isEmpty else { return }

        let task = Task { [weak self, sleep] in
            await sleep(Self.hold)
            guard !Task.isCancelled, self?.fadeOut(hunks) == true else { return }

            await sleep(Self.fade)
            guard !Task.isCancelled else { return }

            self?.putOut(hunks)
        }
        batches.append((hunks, task))
    }

    /// Returns whether there is anything to wait for: without motion they just go.
    private func fadeOut(_ hunks: Set<EditorHunk.ID>) -> Bool {
        guard !reducesMotion() else {
            putOut(hunks)
            return false
        }

        for hunk in hunks { lights[hunk]?.isFading = true }
        onChange()
        return true
    }
}
#endif
