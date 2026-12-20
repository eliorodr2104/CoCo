import Foundation

/// SidebarThread summarizes one chat row grouped under a project in the sidebar.
nonisolated struct SidebarThread: Identifiable, Hashable, Sendable, Codable {

    let id           : UUID
    var title        : String
    var lastMessageAt: Date
    var status       : SidebarThreadStatus

    init(
        id           : UUID = UUID(),
        title        : String,
        lastMessageAt: Date,
        status       : SidebarThreadStatus = .idle
    ) {
        self.id            = id
        self.title         = title
        self.lastMessageAt = lastMessageAt
        self.status        = status
    }
}
