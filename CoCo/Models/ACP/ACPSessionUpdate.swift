import Foundation

/// Normalized streaming event produced by an `ACPClient` for transcript and UI consumers.
nonisolated enum ACPSessionUpdate: Sendable, Hashable {

    case agentMessageChunk(sessionID: String, text: String)
    /// The message under way is whole: what the agent says next is another one.
    case agentMessageEnded(sessionID: String)
    case agentThoughtChunk(sessionID: String, text: String)
    case toolCall(sessionID: String, update: ACPToolCallUpdate)
    case toolCallUpdate(sessionID: String, update: ACPToolCallUpdate)
    case plan(sessionID: String, entries: [String])
    case permissionRequested(ACPPermissionRequest)
    case turnCompleted(sessionID: String, stopReason: String)
    case connectionStateChanged(provider: ModelProvider, state: ACPConnectionState)
}
