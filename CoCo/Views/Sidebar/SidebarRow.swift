import Foundation

/// A line of the sidebar, ready to be drawn, with the place it has in the list. Heights are fixed, so where a root
/// goes is known without asking the screen, for rows that were never made too.
nonisolated struct SidebarRow: Identifiable, Equatable, Sendable {

    /// What a header is over.
    struct Group: Equatable, Sendable {

        enum Kind: Sendable {

            case pinned
            case project
            case archived
        }

        let kind      : Kind
        let name      : String
        /// Its chats, and in the archive each project too, whatever is in it.
        let count     : Int
        let isExpanded: Bool
        /// What goes on in it, for when it is closed.
        let summary   : [SidebarReach: Int]
        /// How many of `count` are projects.
        var projects  : Int  = 0
        var isPinned  : Bool = false
        var isArchived: Bool = false
    }

    enum Content: Equatable, Sendable {

        case group(Group)
        /// `project` is told where the header does not say it.
        case chat(SidebarThread, project: String?, isLast: Bool)
        /// In place of chats, where there are none.
        case note(String)
    }

    static let headerHeight: CGFloat = 30
    /// Under the last chat of an open group, over the room the rows have in themselves: enough to tell groups apart.
    static let sectionGap  : CGFloat = 8
    static let chatHeight  : CGFloat = 48
    static let noteHeight  : CGFloat = 26

    /// The groups that are of no project.
    static let pinnedID   = UUID()
    static let archivedID = UUID()

    let id     : UUID
    let groupID: UUID
    let y      : CGFloat
    let height : CGFloat
    let content: Content

    var thread: SidebarThread? {
        if case .chat(let thread, _, _) = content { thread } else { nil }
    }

    /// Where its folder or its node is, down the list.
    var anchorY: CGFloat {
        switch content {
            case .group      : y + height - Self.headerHeight / 2
            case .chat, .note: y + SidebarBranch.nodeY
        }
    }

    /// Where the trunk of a group comes out from under its folder.
    var trunkTop: CGFloat { anchorY + 8 }

    private typealias Chat = (thread: SidebarThread, project: String)

    /// The pinned chats of every project, the projects with the others, those that are pinned first, and the archive:
    /// the chats put away one by one, then whole projects. A filter opens all of them and leaves out those it finds
    /// nothing in.
    static func rows(
        of projects  : [SidebarProject],
        expanded     : Set<UUID>,
        filter       : SidebarFilter = SidebarFilter(),
        alwaysShowing: Set<UUID> = [],
        now          : Date = .now
    ) -> [SidebarRow] {
        var rows: [SidebarRow] = []
        var y   : CGFloat = 0
        func isOpen(_ id: UUID) -> Bool {
            filter.isActive || expanded.contains(id)
        }
        func add(_ id: UUID, in group: UUID, height: CGFloat, _ content: Content) {
            rows.append(SidebarRow(id: id, groupID: group, y: y, height: height, content: content))
            y += height
        }
        /// `inside` are the chats of each project that follows in it, of which it only tells what goes on.
        func add(
            _ id    : UUID,
            _ kind  : Group.Kind,
            _ name  : String,
            _ chats : [Chat],
            inside  : [[Chat]] = [],
            empty   : String? = nil,
            isPinned: Bool = false,
            isAway  : Bool = false
        ) {
            guard !chats.isEmpty || !inside.isEmpty || empty != nil else { return }

            let told    = chats + inside.joined()
            let summary = Dictionary(grouping: told) { SidebarReach(thread: $0.thread, isSelected: false) }
            add(
                id,
                in    : id,
                height: headerHeight + gap(after: rows.last),
                .group(Group(
                    kind      : kind,
                    name      : name,
                    count     : chats.count + inside.count,
                    isExpanded: isOpen(id),
                    summary   : summary.mapValues(\.count),
                    projects  : inside.count,
                    isPinned  : isPinned,
                    isArchived: isAway
                ))
            )
            guard isOpen(id) else { return }

            for (index, chat) in chats.enumerated() {
                add(
                    chat.thread.id,
                    in    : id,
                    height: chatHeight,
                    .chat(chat.thread, project: kind == .project ? nil : chat.project, isLast: index == chats.count - 1)
                )
            }
            if chats.isEmpty, let empty {
                // It is the only thing in its group.
                add(noteID(of: id), in: id, height: noteHeight, .note(empty))
            }
        }
        func add(_ found: (project: SidebarProject, chats: [Chat], empty: String?)) {
            add(
                found.project.id,
                .project,
                found.project.name,
                found.chats,
                empty   : found.empty,
                isPinned: found.project.isPinned,
                isAway  : found.project.isArchived
            )
        }

        let shown = projects.map { project in
            project.threads
                .filter { filter.matches($0, in: project.name, now: now) || alwaysShowing.contains($0.id) }
                .map { (thread: $0, project: project.name) }
        }
        // What each project has under its own name: all but its archived chats, and its pinned ones unless it is
        // put away itself, which they are with it.
        let found = zip(projects, shown).map { project, chats in
            let isFound = !filter.isActive || filter.count == 0 && filter.finds(project.name)
            return (
                project: project,
                chats  : chats.filter { !$0.thread.isArchived && (project.isArchived || !$0.thread.isPinned) },
                empty  : isFound ? (project.threads.isEmpty ? "No chats yet" : "No other chats") : nil
            )
        }
        let pinned = zip(projects, shown).filter { !$0.0.isArchived }.flatMap { $0.1 }
        add(pinnedID, .pinned, "Pinned", pinned.filter { $0.thread.isPinned && !$0.thread.isArchived })

        let here = found.filter { !$0.project.isArchived }
        for one in here.filter(\.project.isPinned) + here.filter({ !$0.project.isPinned }) { add(one) }

        let away = found
            .filter { $0.project.isArchived && (!$0.chats.isEmpty || $0.empty != nil) }
            .sorted { ($0.project.archivedAt ?? .distantPast) > ($1.project.archivedAt ?? .distantPast) }
        add(
            archivedID,
            .archived,
            "Archived",
            shown.joined().filter(\.thread.isArchived).sorted {
                ($0.thread.archivedAt ?? .distantPast) > ($1.thread.archivedAt ?? .distantPast)
            },
            inside: away.map(\.chats)
        )
        if isOpen(archivedID) {
            for one in away { add(one) }
        }
        return rows
    }

    /// Closed groups follow each other as the rows of any list. Only what is open needs room under it.
    private static func gap(after row: SidebarRow?) -> CGFloat {
        switch row?.content {
            case nil, .group : 0
            case .chat, .note: sectionGap
        }
    }

    /// Another ID than the group's, and the same each time.
    private static func noteID(of group: UUID) -> UUID {
        var bytes = group.uuid
        bytes.0 = ~bytes.0
        return UUID(uuid: bytes)
    }
}
