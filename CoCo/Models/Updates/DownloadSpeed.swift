import Foundation

/// How fast a download goes. Its pieces come many a second and unevenly, so they are counted over a moment at a time,
/// and each moment moves the number only part of the way.
nonisolated struct DownloadSpeed: Equatable, Sendable {

    /// How often the number may change.
    static let interval = Duration.milliseconds(500)
    /// How long the past weighs: a change of pace is all but there after three of these.
    private static let memory = 1.2

    /// Bytes a second; nil until there is a whole moment to tell from.
    private(set) var rate: Double?

    private var start: ContinuousClock.Instant
    private var bytes: Int64 = 0

    init(at start: ContinuousClock.Instant) {
        self.start = start
    }

    /// Whether `rate` changed.
    mutating func receive(_ count: Int64, at now: ContinuousClock.Instant) -> Bool {
        bytes += max(count, 0)
        let time = start.duration(to: now)
        guard time >= Self.interval else { return false }

        let seconds = time / .seconds(1)
        let latest  = Double(bytes) / seconds
        rate  = rate.map { $0 + (latest - $0) * (1 - exp(-seconds / Self.memory)) } ?? latest
        start = now
        bytes = 0
        return true
    }
}
