#if os(macOS)
import Foundation

extension ConversationViewModel {

    /// Reports a turn that reached its agent. One that never got there has nothing to count.
    func reportUsage(
        of turn: ConversationTurn,
        failed : Bool = false,
        usage  : TurnUsage? = nil
    ) {
        guard let promptedAt = turn.promptedAt else { return }

        sessionUsage[turn.conversationID]?.finishTurn(usage)
        onTurnMeasured?(
            turn,
            TurnMeasure(
                seconds: Date.now.timeIntervalSince(promptedAt),
                failed : failed,
                usage  : usage
            )
        )
    }

    /// Keeps what an agent says of its context and its cost while it works.
    func noteContext(
        _ update: ProviderSessionUpdate,
        in id   : UUID
    ) {
        switch update {
        case .contextUpdated(_, let tokens, let window):
            sessionUsage[id]?.noteContext(tokens: tokens, window: window)
        case .contextCompacted:
            sessionUsage[id]?.noteCompaction()
        case .costUpdated(_, let cost):
            sessionUsage[id]?.noteCost(cost)
        default:
            break
        }
    }
}
#endif
