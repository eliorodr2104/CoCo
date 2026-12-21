import Foundation

/// Agent-initiated request asking the client to approve or reject a sensitive tool call.
nonisolated struct ACPPermissionRequest: Sendable, Hashable, Identifiable {

    let requestID: Int
    let sessionID: String
    let toolCall : ACPToolCallUpdate?
    let options  : [ACPPermissionOption]

    var id: Int { requestID }

    init(
        requestID: Int,
        sessionID: String,
        toolCall : ACPToolCallUpdate?,
        options  : [ACPPermissionOption]
    ) {
        self.requestID = requestID
        self.sessionID = sessionID
        self.toolCall  = toolCall
        self.options   = options
    }
}
