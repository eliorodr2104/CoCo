import Foundation

/// Bounded exponential backoff policy for safe, pre-output CLIProxyAPI retries.
nonisolated struct CLIProxyRetryPolicy: Sendable {

    let maxAttempts: Int
    let baseDelay  : Duration
    let maxDelay   : Duration
    /// Ends early when the task is cancelled.
    let sleep      : @Sendable (Duration) async -> Void

    init(
        maxRetries: Int = 2,
        baseDelay : Duration = .milliseconds(250),
        maxDelay  : Duration = .seconds(5),
        sleep     : @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.maxAttempts = min(max(1 + maxRetries, 1), 6)
        self.baseDelay   = baseDelay
        self.maxDelay    = maxDelay
        self.sleep       = sleep
    }

    func shouldRetry(
        error           : CLIProxyError,
        hasEmittedOutput: Bool,
        attempt         : Int
    ) -> Bool {
        !hasEmittedOutput && error.isRetryable && attempt < maxAttempts
    }

    /// Returns the delay to wait before retrying after `attempt` (1-based), or `nil` when no retry should occur
    /// (including when the server's `Retry-After` exceeds `maxDelay`).
    func delay(
        afterAttempt attempt: Int,
        retryAfter          : TimeInterval? = nil
    ) -> Duration? {
        guard attempt >= 1, attempt < maxAttempts else { return nil }
        if let retryAfter, retryAfter.isFinite, retryAfter > 0 {
            let requested = Duration.seconds(retryAfter)
            return requested <= maxDelay ? requested : nil
        }
        let multiplier = pow(2.0, Double(attempt - 1))
        let baseSeconds = Double(baseDelay.components.seconds) + Double(baseDelay.components.attoseconds) / 1e18
        let maxSeconds = Double(maxDelay.components.seconds) + Double(maxDelay.components.attoseconds) / 1e18
        let computed = min(baseSeconds * multiplier, maxSeconds)
        return .seconds(computed)
    }
}
