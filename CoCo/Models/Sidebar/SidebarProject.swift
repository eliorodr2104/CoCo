import Foundation

/// SidebarProject groups related conversation threads under a collapsible sidebar section.
nonisolated struct SidebarProject: Identifiable, Hashable, Sendable, Codable {

    let id       : UUID
    var name     : String
    var folderURL: URL?
    var threads  : [SidebarThread]

    init(
        id       : UUID = UUID(),
        name     : String,
        folderURL: URL? = nil,
        threads  : [SidebarThread] = []
    ) {
        self.id        = id
        self.name      = name
        self.folderURL = folderURL
        self.threads   = threads
    }
}
