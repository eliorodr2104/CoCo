import Foundation

/// Agent-initiated request asking the client to approve or reject a sensitive tool call.
nonisolated struct ACPPermissionRequest: Sendable, Hashable, Identifiable {

    let requestID: ACPRequestID
    let sessionID: String
    let toolCall : ACPToolCallUpdate?
    let options  : [ACPPermissionOption]
    /// Which agent asked, so that equal session IDs of two providers are told apart.
    let provider : ModelProvider?

    var id: ACPRequestID { requestID }

    init(
        requestID: ACPRequestID,
        sessionID: String,
        toolCall : ACPToolCallUpdate?,
        options  : [ACPPermissionOption],
        provider : ModelProvider? = nil
    ) {
        self.requestID = requestID
        self.sessionID = sessionID
        self.toolCall  = toolCall
        self.options   = options
        self.provider  = provider
    }
}
