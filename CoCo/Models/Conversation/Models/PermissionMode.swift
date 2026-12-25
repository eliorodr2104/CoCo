import Foundation

/// How much an agent may do before it asks, by the agent's own name for it.
nonisolated struct PermissionMode: Sendable, Hashable, Codable, Identifiable {

    let id    : String
    let title : String
    var detail: String?
}
