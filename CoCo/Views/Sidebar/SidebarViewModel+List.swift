import Foundation

/// What the list makes of the projects and the filter.
extension SidebarViewModel {

    var threadCount: Int {
        projects.reduce(0) { $0 + $1.threads.count }
    }

    /// Groups of values to filter by, with the providers there are chats of, and those chosen while there were.
    var filterGroups: [SidebarFilterValue.Group] {
        let known = projects.reduce(into: filter.providers) { known, project in
            known.formUnion(project.threads.lazy.compactMap(\.provider))
        }
        return SidebarFilterValue.groups(providers: ModelProvider.allCases.filter(known.contains))
    }

    func list() {
        let now = Date.now
        rows = SidebarRow.rows(
            of           : projects,
            expanded     : expandedProjectIDs.union(openShelves),
            filter       : filter,
            alwaysShowing: revealed,
            now          : now
        )
        hiddenWaiting = projects.flatMap { project in
            project.threads
                .filter { $0.status == .waiting && !revealed.contains($0.id) && !filter.matches($0, in: project.name, now: now) }
                .map(\.id)
        }
        // Light on its way to a group that is gone would never get there.
        if !lights.isEmpty {
            lights.removeAll { light in !rows.contains { $0.id == light.groupID } }
        }
    }

    func count(_ filter: SidebarFilter) -> Int {
        let now = Date.now
        return projects.reduce(0) { sum, project in
            sum + project.threads.count { filter.matches($0, in: project.name, now: now) }
        }
    }

    /// Fades the chats that a click on `value` would take away. Nothing in the list moves.
    func highlight(_ value: SidebarFilterValue?) {
        highlighted = value
        preview     = value.map(filter.toggling)
    }

    func highlight(
        _ value : SidebarFilterValue,
        isInside: Bool
    ) {
        if isInside {
            highlight(value)
        } else if highlighted == value {
            highlight(nil)
        }
    }

    /// The highlight stays, and fades nothing until it moves: it would show the way back at once.
    func choose(_ value: SidebarFilterValue) {
        filter  = filter.toggling(value)
        preview = nil
    }

    /// Without its values. What is searched for has its own way out.
    func clearFilter() {
        filter  = SidebarFilter(query: filter.query)
        preview = nil
    }

    /// Faded while a value that would leave it out is highlighted. What is searched for is not in question.
    func isDimmed(_ thread: SidebarThread) -> Bool {
        guard var preview else { return false }

        preview.query = ""
        return !preview.matches(thread, in: "", now: .now)
    }

    /// Brings the chats that wait back among the others, whatever the filter says.
    func revealWaiting() {
        revealed.formUnion(hiddenWaiting)
        // A filter opens every project, and a chat that waits is never in the archive.
        list()
    }

    // MARK: Light

    /// Sends light along the root of `threadID`, or to the header of its closed project.
    func shine(
        on threadID: UUID,
        _ way      : SidebarLight.Way,
        isWarm     : Bool = false
    ) {
        guard takesLight, let group = groupID(of: threadID),
              rows.contains(where: { $0.id == group }),
              SidebarLightBudget.admits(group, among: lights) else { return }

        lights.append(SidebarLight(
            id     : UUID(),
            groupID: group,
            chatID : rows.contains { $0.id == threadID } ? threadID : nil,
            way    : way,
            isWarm : isWarm
        ))
    }

    func finishLight(_ id: UUID) {
        lights.removeAll { $0.id == id }
    }

    private func groupID(of threadID: UUID) -> UUID? {
        guard let project = project(holding: threadID),
              let thread = project.threads.first(where: { $0.id == threadID }) else { return nil }

        if thread.isArchived { return SidebarRow.archivedID }
        // In the archive its header may not be there.
        if project.isArchived { return rows.contains { $0.id == project.id } ? project.id : SidebarRow.archivedID }
        return thread.isPinned ? SidebarRow.pinnedID : project.id
    }
}
