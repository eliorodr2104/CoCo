import CoreGraphics

/// A steered message that joined the conversation, and the row it stood in.
nonisolated struct ComposerSteerIntake: Equatable, Sendable {

    let message: OutgoingMessage
    let row    : Int
}
