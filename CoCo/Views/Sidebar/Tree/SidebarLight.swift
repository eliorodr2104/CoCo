import Foundation

/// Light on its way along a root: something happened, and this is where.
nonisolated struct SidebarLight: Identifiable, Equatable, Sendable {

    enum Way: Sendable {

        /// A turn began.
        case toChat
        /// An answer came, or a question.
        case toProject
    }

    let id       : UUID
    let groupID: UUID
    /// Nil when its group is closed: the light is on the header alone.
    let chatID   : UUID?
    let way      : Way
    let isWarm   : Bool
}
