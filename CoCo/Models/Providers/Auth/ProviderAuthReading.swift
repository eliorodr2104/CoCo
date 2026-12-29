/// What some events together say of who is signed in. A provider in neither set is as it was.
nonisolated struct ProviderAuthReading: Sendable, Equatable {

    /// Somebody may have signed in since: only the agent knows, and it is asked by the next message.
    var signedIn : Set<ModelProvider> = []
    var signedOut: Set<ModelProvider> = []
}
