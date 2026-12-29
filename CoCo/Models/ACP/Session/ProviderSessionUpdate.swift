import Foundation

/// Normalized streaming event produced by an `ACPClient` for transcript and UI consumers.
nonisolated enum ProviderSessionUpdate: Sendable, Hashable {

    case agentMessageChunk(sessionID: String, text: String)
    /// The message under way is whole: what the agent says next is another one.
    case agentMessageEnded(sessionID: String)
    case agentThoughtChunk(sessionID: String, text: String)
    case toolCall(sessionID: String, update: ProviderToolCallUpdate)
    case toolCallUpdate(sessionID: String, update: ProviderToolCallUpdate)
    case plan(sessionID: String, entries: [PlanStep])
    case notice(sessionID: String, AgentNotice)
    case permissionRequested(ProviderPermissionRequest)
    /// The agent has all the answers it waited for, and takes again what it may have refused meanwhile.
    case questionsSettled(sessionID: String)
    /// All the commands the session offers from now on.
    case commandsOffered(sessionID: String, commands: [AgentCommand])
    /// How full the session's context is, and its size when the agent says that too.
    case contextUpdated(sessionID: String, tokens: Int, window: Int?)
    case contextCompacted(sessionID: String)
    /// What the session has cost so far.
    case costUpdated(sessionID: String, AgentCost)
    /// How much of the plan is used, which is the account's and no session's.
    case limitsUpdated(ProviderLimits)
    /// The last word on a turn, however it ended: nothing more of it comes.
    case turnCompleted(sessionID: String, stopReason: String)
    case connectionStateChanged(provider: ModelProvider, state: ProviderConnectionState)
}
