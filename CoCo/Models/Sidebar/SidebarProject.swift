import Foundation

/// SidebarProject groups related conversation threads under a collapsible sidebar section.
nonisolated struct SidebarProject: Identifiable, Hashable, Sendable, Codable {

    let id        : UUID
    var name      : String
    var folderURL : URL?
    var threads   : [SidebarThread]
    var isPinned  : Bool
    var isArchived: Bool
    var archivedAt: Date?

    init(
        id        : UUID = UUID(),
        name      : String,
        folderURL : URL? = nil,
        threads   : [SidebarThread] = [],
        isPinned  : Bool = false,
        isArchived: Bool = false,
        archivedAt: Date? = nil
    ) {
        self.id         = id
        self.name       = name
        self.folderURL  = folderURL
        self.threads    = threads
        self.isPinned   = isPinned
        self.isArchived = isArchived
        self.archivedAt = archivedAt
    }

    /// Nobody works in it, and nothing in it waits for the person.
    var canBeArchived: Bool {
        threads.allSatisfy(\.canBeArchived)
    }
}
