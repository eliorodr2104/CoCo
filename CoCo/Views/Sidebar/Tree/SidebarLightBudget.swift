import Foundation

/// How much light may travel at once. What comes in on top of it changes its row and nothing else: ten answers
/// together are one thing that happened.
nonisolated enum SidebarLightBudget {

    static let inSidebar = 3

    static func admits(
        _ groupID: UUID,
        among lights: [SidebarLight]
    ) -> Bool {
        lights.count < inSidebar && !lights.contains { $0.groupID == groupID }
    }
}
