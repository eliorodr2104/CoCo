import Foundation

/// Summarizes an in-flight turn from the current transcript items.
nonisolated struct RunningTurn: Sendable, Equatable {

    let step: String?

    /// Nil unless something says a turn is going: a tool line that runs, a request that waits, or the thinking line.
    init?(_ items: [TranscriptItem]) {
        guard items.contains(where: { $0.kind == .thinking || $0.isRunningTools }) || Self.waitsForPerson(items) else {
            return nil
        }

        if case .toolRun(let steps, _, _, _) = items.last(where: \.isRunningTools)?.kind {
            step = steps.last { $0.state != .failed }?.line
        } else {
            step = nil
        }
    }

    /// Whether the agent asked something since the person last wrote, and has no answer yet.
    static func waitsForPerson(_ items: [TranscriptItem]) -> Bool {
        for item in items.reversed() {
            if item.isPendingRequest { return true }
            if case .personMessage = item.kind { return false }
        }
        return false
    }
}
