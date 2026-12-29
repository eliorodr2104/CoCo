import Foundation

/// One agent taking a chat over from another.
nonisolated struct ProviderHandoff: Sendable, Hashable, Codable {

    let from : ModelProvider
    let to   : ModelProvider
    /// The name of the model that goes on, as it was then.
    let model: String?
}
