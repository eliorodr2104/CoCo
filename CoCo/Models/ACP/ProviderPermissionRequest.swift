import Foundation

/// Agent-initiated request asking the client to approve or reject a sensitive tool call.
nonisolated struct ProviderPermissionRequest: Sendable, Hashable, Identifiable {

    let requestID: ACPRequestID
    let sessionID: String
    let toolCall : ProviderToolCallUpdate?
    let options  : [ProviderPermissionOption]
    /// Which agent asked, so that equal session IDs of two providers are told apart.
    let provider : ModelProvider?

    var id: ACPRequestID { requestID }

    init(
        requestID: ACPRequestID,
        sessionID: String,
        toolCall : ProviderToolCallUpdate?,
        options  : [ProviderPermissionOption],
        provider : ModelProvider? = nil
    ) {
        self.requestID = requestID
        self.sessionID = sessionID
        self.toolCall  = toolCall
        self.options   = options
        self.provider  = provider
    }
}
