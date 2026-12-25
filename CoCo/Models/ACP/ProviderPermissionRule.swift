import Foundation

/// Explicit user-approved permission rule strictly scoped to a single provider, project folder,
/// tool kind, action title and target (`COCO-006`).
nonisolated struct ProviderPermissionRule: Sendable, Hashable, Identifiable, Codable {

    enum Decision: String, Sendable, Hashable, Codable {
        case allow
        case deny
    }

    let id         : UUID
    let provider   : ModelProvider
    let projectPath: String
    let toolKind   : ProviderToolCallUpdate.Kind?
    let matchTitle : String
    /// The resolved paths and the command it covers. Empty only in rules saved before targets were.
    let targets    : [String]
    let decision   : Decision
    let createdAt  : Date

    init(
        id         : UUID = UUID(),
        provider   : ModelProvider,
        projectPath: String,
        toolKind   : ProviderToolCallUpdate.Kind?,
        matchTitle : String,
        targets    : [String],
        decision   : Decision,
        createdAt  : Date = Date()
    ) {
        self.id          = id
        self.provider    = provider
        self.projectPath = projectPath
        self.toolKind    = toolKind
        self.matchTitle  = matchTitle
        self.targets     = targets
        self.decision    = decision
        self.createdAt   = createdAt
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id          = try container.decode(UUID.self, forKey: .id)
        provider    = try container.decode(ModelProvider.self, forKey: .provider)
        projectPath = try container.decode(String.self, forKey: .projectPath)
        toolKind    = try container.decodeIfPresent(ProviderToolCallUpdate.Kind.self, forKey: .toolKind)
        matchTitle  = try container.decode(String.self, forKey: .matchTitle)
        targets     = try container.decodeIfPresent([String].self, forKey: .targets) ?? []
        decision    = try container.decode(Decision.self, forKey: .decision)
        createdAt   = try container.decode(Date.self, forKey: .createdAt)
    }

    func matches(
        provider   : ModelProvider,
        projectPath: String,
        toolKind   : ProviderToolCallUpdate.Kind?,
        title      : String,
        targets    : [String]
    ) -> Bool {
        guard self.provider == provider,
              !projectPath.isEmpty,
              self.projectPath == projectPath,
              !matchTitle.isEmpty,
              self.matchTitle == title,
              self.toolKind == toolKind else {
            return false
        }
        // An older rule names no target: it still refuses, and no longer allows.
        return self.targets.isEmpty ? decision == .deny : self.targets == targets
    }
}
