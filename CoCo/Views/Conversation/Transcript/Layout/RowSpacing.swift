import Foundation

/// The room between two rows: little between the steps of one turn, more between two messages, most where the
/// agent is done and the person speaks. A message already ends with a line of its own, for its time and buttons.
nonisolated enum RowSpacing {

    static let nextTurn  : CGFloat = 24
    static let answer    : CGFloat = 16
    static let messages  : CGFloat = 14
    static let steps     : CGFloat = 12
    static let group     : CGFloat = 6

    static func between(
        _ above  : TranscriptItem,
        and below: TranscriptItem
    ) -> CGFloat {
        switch (above.kind, below.kind) {
        case (.personMessage, .personMessage):                           below.continuesGroup ? group : steps
        case (.daySeparator, _), (_, .daySeparator):                     steps
        case (.providerChanged, _):                                      answer
        case (_, .providerChanged):                                      nextTurn
        case (_, .personMessage):                                        nextTurn
        case (.personMessage, _):                                        answer
        case (.assistantReply, .assistantReply):                         messages
        case (.toolRun, .toolRun), (.toolRun, .agentInteraction), (.agentInteraction, .toolRun): group
        case (.assistantReply, _):                                       group
        default:                                                         steps
        }
    }
}
