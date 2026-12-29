import Foundation

/// Composite runtime key for active turn adapters so identical session IDs across providers
/// or reconnected client generations never collide.
nonisolated struct SessionAdapterKey: Sendable, Hashable {

    let provider            : ModelProvider
    let sessionID           : String
    let connectionGeneration: UUID
}
