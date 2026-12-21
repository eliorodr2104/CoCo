import Foundation

/// Policy seam deciding how agent-initiated `session/request_permission` requests are answered.
nonisolated protocol ACPPermissionHandling: Sendable {

    /// Returns the chosen `optionID`, or `nil` to cancel the permission request.
    func chooseOption(for request: ACPPermissionRequest) async -> String?
}
