#if DEBUG && os(macOS)
import Foundation

/// Eight projects of forty chats, the same every time.
nonisolated enum PrototypeSamples {

    static let chatsPerProject = 40

    private static let names = [
        "CoCo App", "Backend Sync", "Design System", "Website", "Release Tools", "Payments", "Docs", "Experiments",
    ]

    private static let titles = [
        "Transcript wiring", "Model picker layout", "Token refresh retry", "Drop shadow on the composer",
        "Archive schema notes", "Glass droplet animation", "Fix the flaky upload test", "Rename the session store",
        "Contrast on light themes", "Keyboard focus in the list", "Move parsing off the main thread",
        "Read limits from the server", "Shorter launch screen", "Migrate the old history", "Icon for the installer",
        "Why does the build warn?", "Search inside messages", "Empty state copy", "Cache the thumbnails",
        "Split the settings window",
    ]

    /// What the first chats of each project are up to, so that every state is on the first screen.
    private static let states: [[Int: SidebarThreadStatus]] = [
        [0: .working, 3: .waiting, 5: .finished, 7: .error],
        [1: .finished, 2: .working],
        [0: .waiting],
        [4: .finished, 6: .error],
        [2: .working],
        [:],
        [1: .finished],
        [3: .working, 9: .finished],
    ]

    static func projects(now: Date) -> [PrototypeProject] {
        names.enumerated().map { project, name in
            PrototypeProject(
                id   : UUID(),
                name : name,
                chats: (0 ..< chatsPerProject).map { index in
                    let status = states[project][index] ?? .idle
                    return PrototypeChat(
                        thread  : SidebarThread(
                            title         : titles[(index + project * 7) % titles.count],
                            lastMessageAt : now.addingTimeInterval(-Double(index * index) * 1_900 - Double(project) * 600),
                            status        : status,
                            hasUnreadReply: status == .finished
                        ),
                        provider: PrototypeFilter.providers[(index * 3 + project) % PrototypeFilter.providers.count]
                    )
                }
            )
        }
    }
}
#endif
