#if os(macOS)
import Foundation

extension TranscriptController {

    /// What the turn that just ended left broken.
    var openFailure: MessageQuote? {
        Self.openFailure(in: rows, since: failuresSince)
    }

    /// The step to look into after the last turn: the last thing it did, when that failed, or the last failure of
    /// a turn that broke off. Nil while the agent works, when it went on and put things right, and when the person
    /// stopped it.
    nonisolated static func openFailure(in rows: [PreparedRow], since date: Date) -> MessageQuote? {
        let start = rows.lastIndex { if case .personMessage = $0.item.kind { true } else { false } }
        let turn  = rows[(start.map { $0 + 1 } ?? 0)...]
        guard RunningTurn(turn.map(\.item)) == nil,
              let end = turn.last(where: { $0.item.ending != nil }), end.item.date >= date else { return nil }

        let steps = turn.flatMap { row -> [(row: PreparedRow, index: Int, state: ToolStep.State)] in
            guard case .toolRun(let steps, _, _, _) = row.item.kind else { return [] }

            return steps.enumerated().compactMap { $1.kind == .thought ? nil : (row, $0, $1.state) }
        }
        let open = switch end.item.ending {
        case .completed:     steps.last.flatMap { $0.state == .failed ? $0 : nil }
        case .failed:        steps.last { $0.state == .failed }
        case .stopped, nil:  steps.last { _ in false }
        }
        return open.flatMap { $0.row.failure(ofStep: $0.index) }
    }
}
#endif
