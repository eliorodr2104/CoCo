import Foundation

/// A session that is ready for a prompt.
nonisolated struct OpenedSession: Sendable, Hashable {

    let id       : String
    /// The agent knows what was said before. When it does not, the first message has to tell it.
    let remembers: Bool
}
