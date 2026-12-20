import Foundation

/// Summarizes an in-flight turn from the current transcript items.
nonisolated struct RunningTurn: Sendable, Equatable {

    let step: String?
    let hasReplied: Bool

    init?(_ items: [TranscriptItem]) {
        guard case .thinking(_, let replies) = items.last(where: { $0.kind == .thinking })?.id else {
            return nil
        }

        let line = items.last { item in
            if case .toolRun(_, _, nil, _) = item.kind { true } else { false }
        }
        if case .toolRun(let steps, _, _, _) = line?.kind {
            step = steps.last { $0.state != .failed }?.line
        } else {
            step = nil
        }
        hasReplied = replies > 0
    }
}
