import Foundation

/// SidebarThread summarizes one chat row grouped under a project in the sidebar.
nonisolated struct SidebarThread: Identifiable, Hashable, Sendable, Codable {

    let id            : UUID
    var title         : String
    var lastMessageAt : Date
    var status        : SidebarThreadStatus
    /// An answer came while another chat was on screen, and this one was not opened since.
    var hasUnreadReply: Bool
    var isPinned      : Bool
    var isArchived    : Bool
    var archivedAt    : Date?
    /// Who answered last in it; nil before its first turn.
    var provider      : ModelProvider?

    init(
        id            : UUID = UUID(),
        title         : String,
        lastMessageAt : Date,
        status        : SidebarThreadStatus = .idle,
        hasUnreadReply: Bool = false,
        isPinned      : Bool = false,
        isArchived    : Bool = false,
        archivedAt    : Date? = nil,
        provider      : ModelProvider? = nil
    ) {
        self.id             = id
        self.title          = title
        self.lastMessageAt  = lastMessageAt
        self.status         = status
        self.hasUnreadReply = hasUnreadReply
        self.isPinned       = isPinned
        self.isArchived     = isArchived
        self.archivedAt     = archivedAt
        self.provider       = provider
    }

    /// Not at work, and not waiting for the person.
    var canBeArchived: Bool {
        status != .working && status != .waiting
    }

    /// The state in words. A chat that is done has nothing to say once its answer is read.
    var stateTitle: String {
        switch status {
            case .finished:
                hasUnreadReply ? "New reply" : SidebarThreadStatus.idle.title
            case .idle, .working, .waiting, .error:
                hasUnreadReply ? "\(status.title), new reply" : status.title
        }
    }
}
