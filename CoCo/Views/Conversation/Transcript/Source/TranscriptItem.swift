import Foundation

/// One row of the transcript produced by `ConversationProjection`, with stable identity.
nonisolated struct TranscriptItem: Sendable, Hashable, Identifiable {

    enum ID: Sendable, Hashable {
        case message(UUID)
        case event(UUID)
        case toolRun(UUID)
        case interaction(UUID)
        case notice(UUID)
        case thinking(execution: UUID, replies: Int)
        case day(Date)
        /// No row of its own but a step of the plan `event`, which opens by itself.
        case planStep(event: UUID, index: Int)

        /// The row it is, or is in.
        var row: ID {
            if case .planStep(let event, _) = self { .event(event) } else { self }
        }
    }

    enum TurnEnding: Sendable, Hashable {
        case completed
        case stopped
        case failed
    }

    enum ContextChange: Sendable, Hashable {
        case compacted
        case compactedAutomatically
        case freshStart
    }

    enum Kind: Sendable, Hashable {
        case personMessage(text: String, delivery: MessageDelivery, badge: DeliveryBadge?)
        case assistantReply(text: String, isInterrupted: Bool)
        case toolRun(steps: [ToolStep], isExpanded: Bool, ending: TurnEnding?, duration: TimeInterval?)
        case agentInteraction(AgentInteraction)
        case thinking
        case daySeparator(label: String)
        case contextSeparator(ContextChange)
        case providerChanged(ProviderHandoff)
        /// `open` are the steps shown whole, and it is live while the agent works by it.
        case plan([PlanStep], open: Set<Int> = [], isLive: Bool = false)
        case notice(String)
        case executionFailed(reason: String, suggestions: [TerminalCommandSuggestion] = [])
        /// The end of a turn whose last word was no message, which would say it itself (`turn`).
        case turnEnded(TurnStatus)
        case activityNotShown
    }

    let id: ID
    let kind: Kind
    let date: Date
    let authorID: UUID?
    let continuesGroup: Bool
    var endsGroup = false
    var quotes: [MessageQuote] = []
    var attachments: [MessageAttachment] = []
    /// How the turn ended, on the last thing it said.
    var turn: TurnStatus?

    /// How a turn ended here, when one did.
    var ending: TurnEnding? {
        switch kind {
        case .turnEnded(let status): status.ending
        case .executionFailed:       .failed
        default:                     turn?.ending
        }
    }

    var isSeparator: Bool {
        switch kind {
        case .daySeparator, .contextSeparator, .providerChanged: true
        default: false
        }
    }

    var disclosure: Bool? {
        switch kind {
        case .toolRun(_, let isExpanded, _, _): isExpanded
        // Open, it is a card with a button of its own to fold it.
        case .agentInteraction(let interaction) where interaction.isCollapsed: false
        default: nil
        }
    }

    /// Whether it is a question or a permission the agent waits on.
    var isPendingRequest: Bool {
        if case .agentInteraction(let interaction) = kind { interaction.isPending } else { false }
    }

    /// A tool line of a turn still going.
    var isRunningTools: Bool {
        if case .toolRun(_, _, nil, _) = kind { true } else { false }
    }

    var messageID: UUID? {
        if case .message(let id) = id { id } else { nil }
    }

    var isQuotable: Bool {
        messageID != nil
    }

    var copyText: String {
        switch kind {
        case .personMessage(let text, _, _), .assistantReply(let text, _):
            // A message can be nothing but what its quotes say.
            text.isEmpty ? quotes.compactMap(\.note).joined(separator: "\n\n") : text
        case .toolRun(let steps, let isExpanded, let ending, _):
            ToolStep.copyText(of: steps, isExpanded: isExpanded, ending: ending)
        case .agentInteraction(let interaction):
            interaction.compactSummary
        case .daySeparator(let label):
            label
        case .contextSeparator(let change):
            TranscriptWording.context(change, at: date)
        case .providerChanged(let handoff):
            TranscriptWording.handoff(handoff)
        case .plan(let steps, _, _):
            PlanStep.written(steps)
        case .notice(let text):
            NoticeLine(text).spoken
        case .executionFailed(let reason, _):
            reason
        case .activityNotShown:
            TranscriptWording.activityNotShown
        case .turnEnded(let status):
            status.label
        case .thinking:
            ""
        }
    }

    func with(kind: Kind? = nil, continuesGroup: Bool? = nil) -> TranscriptItem {
        TranscriptItem(
            id: id,
            kind: kind ?? self.kind,
            date: date,
            authorID: authorID,
            continuesGroup: continuesGroup ?? self.continuesGroup,
            endsGroup: endsGroup,
            quotes: quotes,
            attachments: attachments,
            turn: turn
        )
    }
}
