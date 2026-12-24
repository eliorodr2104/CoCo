#if DEBUG && os(macOS)
import Foundation

/// A made-up chat: what the sidebar knows of one already, and who answers in it.
nonisolated struct PrototypeChat: Identifiable, Equatable, Sendable {

    var thread  : SidebarThread
    let provider: ModelProvider

    var id: UUID { thread.id }

    /// Something of it is moving, or is there to be seen.
    var matters: Bool {
        thread.hasUnreadReply || [.working, .waiting, .error].contains(thread.status)
    }
}
#endif
