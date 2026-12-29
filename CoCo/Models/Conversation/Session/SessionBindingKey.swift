import Foundation

/// Composite identity key for durable remote session bindings scoped by conversation, provider,
/// profile identity, and normalized workspace directory.
nonisolated struct SessionBindingKey: Sendable, Hashable, Codable {

    let conversationID: UUID
    let provider      : ModelProvider
    let profileID     : UUID?
    let cwd           : String?

    init(
        conversationID: UUID,
        provider      : ModelProvider,
        profileID     : UUID? = nil,
        cwd           : String? = nil
    ) {
        self.conversationID = conversationID
        self.provider       = provider
        self.profileID      = profileID
        self.cwd            = cwd.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
    }

    init(binding: PersistedConversationSnapshot.SessionBinding) {
        self.init(
            conversationID: binding.conversationID,
            provider      : binding.provider,
            profileID     : binding.profileID,
            cwd           : binding.cwd
        )
    }
}
