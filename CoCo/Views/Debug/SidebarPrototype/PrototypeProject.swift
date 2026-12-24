#if DEBUG && os(macOS)
import Foundation

nonisolated struct PrototypeProject: Identifiable, Equatable, Sendable {

    let id        : UUID
    let name      : String
    var chats     : [PrototypeChat]
    var isExpanded = true
}
#endif
