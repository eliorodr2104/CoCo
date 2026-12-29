import Foundation

/// A turn that ended without a whole answer, and what the agent refused it with.
nonisolated struct TurnFailure: Sendable, Equatable {

    let conversationID: UUID
    let provider      : ModelProvider
    /// Nil when the answer was cut short, or when what went wrong was not the agent's.
    let error         : ProviderError?

    /// The agent said that nobody is signed in to it. Its words are never looked at: any failure can mention a sign-in.
    var isSignedOut: Bool {
        if case .signInRequired? = error { true } else { false }
    }
}
