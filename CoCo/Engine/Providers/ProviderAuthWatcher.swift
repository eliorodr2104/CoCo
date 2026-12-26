#if os(macOS)
import Foundation

/// Watches the files agents sign in with, and hears of everything else after which a sign-in may have changed.
///
/// There is no timer: with nothing happening, nothing runs. It starts no process and reads no file. What is asked of a
/// marker is whether it is there, which file it is and when it changed.
actor ProviderAuthWatcher: ProviderAuthWatching {

    nonisolated let readings: AsyncStream<ProviderAuthReading>

    private static let agents = ModelProvider.allCases.filter { APIProfileKind(provider: $0) == nil }

    private let markers : [ProviderAuthMarker]
    private let window  : Duration
    private let cooldown: Duration
    private let told    : AsyncStream<ProviderAuthReading>.Continuation
    private let events  : AsyncStream<ProviderAuthEvent>.Continuation

    /// One for each marker: of the file, or of its folder until there is one.
    private var watches: [ModelProvider: FileWatch] = [:]
    /// The markers as they were last seen.
    private var stamps : [ModelProvider: ProviderAuthStamp] = [:]
    /// Those that were seen with a marker, whose absence means something: any other may keep its sign-in elsewhere.
    private var marked : Set<ModelProvider> = []

    /// What the events since the last reading say. The last word on a provider counts.
    private var pending     = ProviderAuthReading()
    /// Something other than a marker asks for a reading, which it gets with nothing new in it, too.
    private var isAwaited   = false
    private var next        : Task<Void, Never>?
    private var lastReading : ContinuousClock.Instant?

    /// Events are gathered for `window` from the first, and `cooldown` is the least between two readings.
    init(
        markers : [ProviderAuthMarker],
        window  : Duration = .milliseconds(250),
        cooldown: Duration = .seconds(2)
    ) {
        let (readings, told) = AsyncStream.makeStream(of: ProviderAuthReading.self)
        let (heard, events)  = AsyncStream.makeStream(of: ProviderAuthEvent.self)
        self.markers  = markers
        self.window   = window
        self.cooldown = cooldown
        self.readings = readings
        self.told     = told
        self.events   = events
        Task { [weak self] in
            await self?.begin()
            for await event in heard { await self?.take(event) }
        }
    }

    deinit {
        next?.cancel()
        events.finish()
        told.finish()
    }

    nonisolated func note(_ event: ProviderAuthEvent) {
        events.yield(event)
    }

    private func begin() {
        for marker in markers {
            watch(marker)
            stamp(marker)
        }
    }

    private func take(_ event: ProviderAuthEvent) {
        switch event {
        case .markerTouched, .windowBecameKey:
            break
        case .leftSettings, .terminalClosed, .refreshed:
            // Nothing tells of these, so whoever was signed out may not be any more.
            for provider in Self.agents where !marked.contains(provider) { settle(provider, isSignedIn: true) }
        case .signInRequired(let provider):
            // What the agent did to its own file until now is no sign-in.
            restamp(provider)
            settle(provider, isSignedIn: false)
        case .answered(let provider):
            restamp(provider)
            settle(provider, isSignedIn: true)
        }
        if event != .markerTouched { isAwaited = true }
        guard next == nil else { return }

        let now   = ContinuousClock.now
        let start = max(now + window, lastReading.map { $0 + cooldown } ?? now)
        next = Task { [weak self] in
            try? await Task.sleep(until: start)
            await self?.read()
        }
    }

    private func read() {
        next        = nil
        lastReading = .now
        for marker in markers {
            // Before it is looked at, for nothing to be missed in between. The one there was may be of a file replaced.
            watch(marker)
            let old = stamps[marker.provider]
            let new = stamp(marker)
            if new != old { settle(marker.provider, isSignedIn: new != nil) }
        }
        guard isAwaited || pending != ProviderAuthReading() else { return }

        told.yield(pending)
        pending   = ProviderAuthReading()
        isAwaited = false
    }

    private func settle(_ provider: ModelProvider, isSignedIn: Bool) {
        if isSignedIn {
            pending.signedIn.insert(provider)
            pending.signedOut.remove(provider)
        } else {
            pending.signedOut.insert(provider)
            pending.signedIn.remove(provider)
        }
    }

    private func watch(_ marker: ProviderAuthMarker) {
        let onChange: @Sendable () -> Void = { [events] in events.yield(.markerTouched) }
        // The folder only while there is no file in it: agents write other things there all the time.
        watches[marker.provider] = FileWatch(marker.url, onChange: onChange)
            ?? FileWatch(marker.url.deletingLastPathComponent(), onChange: onChange)
    }

    @discardableResult
    private func stamp(_ marker: ProviderAuthMarker) -> ProviderAuthStamp? {
        let stamp = ProviderAuthStamp(of: marker.url)
        stamps[marker.provider] = stamp
        if stamp != nil { marked.insert(marker.provider) }
        return stamp
    }

    private func restamp(_ provider: ModelProvider) {
        for marker in markers where marker.provider == provider { stamp(marker) }
    }
}
#endif
