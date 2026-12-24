#if DEBUG && os(macOS)
import Foundation

/// Light on its way along a root: something happened, and this is where.
nonisolated struct PrototypeLight: Identifiable, Equatable, Sendable {

    enum Way: Sendable {

        /// A turn began.
        case toChat
        /// An answer came, or a question.
        case toProject
    }

    let id       : UUID
    let projectID: UUID
    /// Nil when its project is closed: the light is on the header alone.
    let chatID   : UUID?
    let way      : Way
    let isWarm   : Bool
}
#endif
