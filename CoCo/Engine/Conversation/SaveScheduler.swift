/// Saves shortly after the last change and never later than `maxWait` after the first one, so a stream that does not
/// pause is saved too. Two saves never overlap.
@MainActor
final class SaveScheduler {

    private let delay  : Duration
    private let maxWait: Duration
    private let save   : () async -> Void

    private var firstChange: ContinuousClock.Instant?
    private var timer      : Task<Void, Never>?
    /// The save that has not begun, and so will hold whatever changes meanwhile.
    private var waiting    : Task<Void, Never>?
    private var last       : Task<Void, Never>?

    init(
        delay  : Duration = .milliseconds(500),
        maxWait: Duration = .seconds(3),
        save   : @escaping () async -> Void
    ) {
        self.delay   = delay
        self.maxWait = maxWait
        self.save    = save
    }

    isolated deinit {
        timer?.cancel()
    }

    func noteChange() {
        let now   = ContinuousClock.now
        let first = firstChange ?? now
        let due   = min(now + delay, first + maxWait)
        firstChange = first
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(until: due, clock: .continuous)
            guard !Task.isCancelled else { return }

            await self?.saveNow()
        }
    }

    /// Saves without waiting any longer, and returns once it is done.
    func saveNow() async {
        timer?.cancel()
        timer       = nil
        firstChange = nil
        if let waiting {
            await waiting.value
            return
        }

        let next = Task { [last] in
            await last?.value
            waiting = nil
            await save()
        }
        waiting = next
        last    = next
        await next.value
    }
}
