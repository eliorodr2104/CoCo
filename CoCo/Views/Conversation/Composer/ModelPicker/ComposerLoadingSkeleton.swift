import Foundation

/// ComposerLoadingSkeleton defines show/reveal timing so fast catalogue loads never flicker.
nonisolated enum ComposerLoadingSkeleton {

    static let threshold: Duration = .milliseconds(150)
    static let minimum  : Duration = .milliseconds(250)

    /// Returns true when loading lasted long enough to present the placeholder skeleton.
    static func shows(readyAfter ready: Duration) -> Bool {
        ready >= threshold
    }

    /// Returns the total duration from load start before revealing loaded content.
    static func reveal(readyAfter ready: Duration) -> Duration {
        shows(readyAfter: ready) ? max(ready, threshold + minimum) : ready
    }
}
