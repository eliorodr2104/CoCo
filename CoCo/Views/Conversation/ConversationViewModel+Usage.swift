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

        onTurnMeasured?(
            turn,
            TurnMeasure(
                seconds: Date.now.timeIntervalSince(promptedAt),
                failed : failed,
                usage  : usage
            )
        )
    }
}
#endif
