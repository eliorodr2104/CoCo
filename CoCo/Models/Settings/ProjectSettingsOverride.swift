import Foundation

/// Sparse per-project overrides layered over device-level preferences (`COCO-008`).
nonisolated struct ProjectSettingsOverride: Sendable, Hashable, Codable, Identifiable {

    let projectID: UUID
    var preferredProvider: ModelProvider?
    var opensToolSteps: Bool?
    var showsTimes: Bool?
    var sendsWithCommandReturn: Bool?

    var id: UUID { projectID }

    var isEmpty: Bool {
        preferredProvider == nil
            && opensToolSteps == nil
            && showsTimes == nil
            && sendsWithCommandReturn == nil
    }

    init(
        projectID: UUID,
        preferredProvider: ModelProvider? = nil,
        opensToolSteps: Bool? = nil,
        showsTimes: Bool? = nil,
        sendsWithCommandReturn: Bool? = nil
    ) {
        self.projectID = projectID
        self.preferredProvider = preferredProvider
        self.opensToolSteps = opensToolSteps
        self.showsTimes = showsTimes
        self.sendsWithCommandReturn = sendsWithCommandReturn
    }
}
