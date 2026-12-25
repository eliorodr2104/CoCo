import Foundation

/// Policy seam deciding how agent-initiated `session/request_permission` requests are answered.
///
/// Cancelling the task that asks withdraws what it asked: nobody waits for the answer any more.
nonisolated protocol ProviderPermissionHandling: Sendable {

    /// Returns the chosen `optionID`, or `nil` to cancel the permission request.
    func chooseOption(for request: ProviderPermissionRequest) async -> String?

    /// Returns what the person made of a question the agent asked in the middle of its work.
    func answer(
        _ question  : AgentInteraction,
        in sessionID: String,
        of provider : ModelProvider
    ) async -> AgentInteraction.Resolution
}

nonisolated extension ProviderPermissionHandling {

    func answer(
        _ question  : AgentInteraction,
        in sessionID: String,
        of provider : ModelProvider
    ) async -> AgentInteraction.Resolution {
        .cancelled
    }
}
