import Foundation

/// Explicit user-approved permission rule strictly scoped to a single provider, project folder,
/// tool kind, and action title (`COCO-006`).
nonisolated struct ACPPermissionRule: Sendable, Hashable, Identifiable, Codable {

    enum Decision: String, Sendable, Hashable, Codable {
        case allow
        case deny
    }

    let id         : UUID
    let provider   : ModelProvider
    let projectPath: String
    let toolKind   : ACPToolCallUpdate.Kind?
    let matchTitle : String
    let decision   : Decision
    let createdAt  : Date

    init(
        id         : UUID = UUID(),
        provider   : ModelProvider,
        projectPath: String,
        toolKind   : ACPToolCallUpdate.Kind?,
        matchTitle : String,
        decision   : Decision,
        createdAt  : Date = Date()
    ) {
        self.id          = id
        self.provider    = provider
        self.projectPath = projectPath
        self.toolKind    = toolKind
        self.matchTitle  = matchTitle
        self.decision    = decision
        self.createdAt   = createdAt
    }

    func matches(
        provider   : ModelProvider,
        projectPath: String,
        toolKind   : ACPToolCallUpdate.Kind?,
        title      : String
    ) -> Bool {
        guard self.provider == provider,
              !projectPath.isEmpty,
              self.projectPath == projectPath,
              !matchTitle.isEmpty,
              self.matchTitle == title else {
            return false
        }
        return self.toolKind == toolKind
    }
}
