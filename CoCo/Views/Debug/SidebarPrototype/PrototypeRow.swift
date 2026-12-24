#if DEBUG && os(macOS)
import Foundation

/// A line of the sidebar, ready to be drawn, with the place it has in the list. Heights are fixed, so where a root
/// goes is known without asking the screen, for rows that were never made too.
nonisolated struct PrototypeRow: Identifiable, Equatable, Sendable {

    enum Content: Equatable, Sendable {

        /// `summary` says what goes on in a closed project.
        case project(name: String, count: Int, isExpanded: Bool, summary: [SidebarThreadStatus: Int])
        case chat(PrototypeChat, isLast: Bool)
    }

    static let headerHeight: CGFloat = 30
    static let sectionGap  : CGFloat = 14
    static let chatHeight  : CGFloat = 48

    let id       : UUID
    let projectID: UUID
    let y        : CGFloat
    let height   : CGFloat
    let content  : Content

    /// Where its folder or its node is, down the list.
    var anchorY: CGFloat {
        switch content {
            case .project: y + height - Self.headerHeight / 2
            case .chat   : y + PrototypeBranch.nodeY
        }
    }

    /// Where the trunk of a project comes out from under its folder.
    var trunkTop: CGFloat { anchorY + 8 }

    static func rows(
        of projects  : [PrototypeProject],
        filter       : PrototypeFilter,
        alwaysShowing: Set<UUID> = [],
        now          : Date
    ) -> [PrototypeRow] {
        var rows: [PrototypeRow] = []
        var y   : CGFloat = 0
        func add(_ id: UUID, in project: UUID, height: CGFloat, _ content: Content) {
            rows.append(PrototypeRow(id: id, projectID: project, y: y, height: height, content: content))
            y += height
        }

        let isFiltering = filter != PrototypeFilter()
        for project in projects {
            let chats = project.chats.filter { filter.matches($0, now: now) || alwaysShowing.contains($0.id) }
            guard !chats.isEmpty || !isFiltering else { continue }

            let isOpen  = project.isExpanded || isFiltering
            let summary = Dictionary(grouping: chats, by: \.thread.status).mapValues(\.count)
            add(
                project.id,
                in    : project.id,
                height: headerHeight + (rows.isEmpty ? 0 : sectionGap),
                .project(name: project.name, count: chats.count, isExpanded: isOpen, summary: summary)
            )
            guard isOpen else { continue }

            for (index, chat) in chats.enumerated() {
                add(chat.id, in: project.id, height: chatHeight, .chat(chat, isLast: index == chats.count - 1))
            }
        }
        return rows
    }
}
#endif
