import CoreGraphics
import Foundation
import Observation

/// SidebarViewModel owns the sidebar project groups, expanded sections, and selected thread, and makes the rows of them.
@Observable
@MainActor
final class SidebarViewModel {

    var projects          : [SidebarProject] {
        didSet { list() }
    }
    /// The chat on screen: its answers are read, however it was opened.
    var selectedThreadID  : UUID? {
        didSet { readReply() }
    }
    var expandedProjectIDs: Set<UUID> {
        didSet { list() }
    }
    /// The pinned chats and the archive, when they are open. Not saved: the archive is closed at each launch.
    private(set) var openShelves: Set<UUID> = [SidebarRow.pinnedID] {
        didSet { list() }
    }

    // MARK: The list

    /// The whole list, made once for each change and not in a view's body.
    var rows              : [SidebarRow] = []
    /// Chats that wait for the person and that the filter would leave out.
    var hiddenWaiting     : [UUID] = []
    /// Chats that stay on screen whatever the filter says, until it changes.
    @ObservationIgnored
    var revealed          : Set<UUID> = []

    // MARK: Filters

    var filter            = SidebarFilter() {
        didSet {
            guard filter != oldValue else { return }

            revealed = []
            list()
        }
    }
    /// The value of the filters under the pointer, or where the arrows are.
    var highlighted       : SidebarFilterValue?
    /// What the filter would be with a click on it.
    var preview           : SidebarFilter?
    var isFilterOpen      = false
    /// The filters are on screen, or on their way there or back.
    var showsFilters      = false
    /// The room the sidebar keeps for its toolbar, in the window. Empty while there is no sidebar.
    var toolbarSlot       = CGRect.zero

    // MARK: Light

    /// On its way along the tree.
    var lights            : [SidebarLight] = []
    /// Whether anyone would see it: the sidebar is on screen, in the window in front, and things may move.
    @ObservationIgnored
    private(set) var takesLight = false

    var draftProjectID    : UUID?
    /// The project whose name is being written, in its own header.
    var renamingProjectID : UUID?
    /// The project of the new chat that waits to be sent, while another chat is on screen.
    private(set) var newChatProjectID: UUID?
    var searchFocusRequest: Int = 0
    /// Answers that arrived in each chat while another was on screen. For the light on their rows alone, so
    /// it is never saved.
    private(set) var replies: [UUID: Int] = [:]
    /// Hook invoked after mutations that should be written to durable storage (`COCO-011`).
    var onStateChanged    : (() -> Void)?
    /// Forgets a project with its chats, once the person has confirmed it. Nil where that is not offered.
    var onRemoveProject   : ((UUID) -> Void)?
    /// Shows a folder in the Finder. Nil where that is not offered.
    var onRevealFolder    : ((URL) -> Void)?

    init(
        projects          : [SidebarProject] = [],
        selectedThreadID  : UUID? = nil,
        expandedProjectIDs: Set<UUID>? = nil
    ) {
        self.projects           = projects
        self.selectedThreadID   = selectedThreadID ?? projects.first?.threads.first?.id
        self.expandedProjectIDs = expandedProjectIDs ?? Set(projects.map(\.id))
        self.draftProjectID     = projects.first?.id
        list()
        readReply()
    }

    var draftProject: SidebarProject? {
        projects.first { $0.id == draftProjectID } ?? projects.first
    }

    var selectedContext: (project: SidebarProject, thread: SidebarThread)? {
        guard let selectedThreadID else { return nil }

        for project in projects {
            if let thread = project.threads.first(where: { $0.id == selectedThreadID }) {
                return (project, thread)
            }
        }
        return nil
    }

    func project(holding threadID: UUID) -> SidebarProject? {
        projects.first { $0.threads.contains { $0.id == threadID } }
    }

    /// The project a chat works in: its own, or the one picked for a chat that is not filed yet.
    func project(ofChat id: UUID) -> SidebarProject? {
        project(holding: id) ?? draftProject
    }

    var windowTitle: String {
        if let context = selectedContext {
            return "\(context.project.name) / \(context.thread.title)"
        }
        if let draftProject {
            return "\(draftProject.name) / New chat"
        }
        return "New chat"
    }

    func isExpanded(_ groupID: UUID) -> Bool {
        expandedProjectIDs.contains(groupID) || openShelves.contains(groupID)
    }

    /// Opens or closes a project, or one of the groups that are of none.
    func toggleProject(_ projectID: UUID) {
        if [SidebarRow.pinnedID, SidebarRow.archivedID].contains(projectID) {
            openShelves.formSymmetricDifference([projectID])
            return
        }
        if expandedProjectIDs.contains(projectID) {
            expandedProjectIDs.remove(projectID)
        } else {
            expandedProjectIDs.insert(projectID)
        }
        onStateChanged?()
    }

    func selectThread(_ threadID: UUID) {
        if selectedThreadID == nil {
            newChatProjectID = draftProjectID
        }
        // Read, it is not what an `Unread` filter looks for any more, and would go from under the pointer.
        if rows.contains(where: { $0.id == threadID }) {
            revealed.insert(threadID)
        }
        selectedThreadID = threadID
        if let owner = projects.first(where: { $0.threads.contains(where: { $0.id == threadID }) }) {
            draftProjectID = owner.id
        }
        onStateChanged?()
    }

    /// Starts drafting a fresh thread whose target project can be picked in the composer, or goes back to the one
    /// being written, and to its project.
    func beginNewThread(resuming: Bool = false) {
        if resuming, selectedThreadID != nil, projects.contains(where: { $0.id == newChatProjectID }) {
            draftProjectID = newChatProjectID
        }
        selectedThreadID = nil
        if draftProjectID == nil {
            draftProjectID = projects.first?.id
        }
        onStateChanged?()
    }

    /// Adds a project backed by `folderURL`, or returns the existing one matching that folder.
    @discardableResult
    func addProject(from folderURL: URL) -> SidebarProject {
        let normalized = folderURL.standardizedFileURL
        if let existing = projects.first(where: {
            $0.folderURL?.standardizedFileURL.path == normalized.path
        }) {
            expandedProjectIDs.insert(existing.id)
            bringBack(existing.id)
            return existing
        }
        let name = normalized.lastPathComponent.isEmpty ? "Project" : normalized.lastPathComponent
        return addProject(
            name     : name,
            folderURL: normalized
        )
    }

    /// Adds a named project (deduplicating matching folder URLs or case-insensitive names).
    @discardableResult
    func addProject(
        name     : String,
        folderURL: URL? = nil
    ) -> SidebarProject {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmed.isEmpty ? "Project" : trimmed
        if let existing = projects.first(where: {
            $0.name.caseInsensitiveCompare(resolvedName) == .orderedSame
                && $0.folderURL?.standardizedFileURL.path == folderURL?.standardizedFileURL.path
        }) {
            expandedProjectIDs.insert(existing.id)
            bringBack(existing.id)
            return existing
        }
        let project = SidebarProject(
            name     : resolvedName,
            folderURL: folderURL
        )
        projects.append(project)
        expandedProjectIDs.insert(project.id)
        onStateChanged?()
        return project
    }

    /// Adopts a project created elsewhere (Settings), keeping its ID so overrides still match.
    func adopt(_ project: SidebarProject) {
        guard !projects.contains(where: {
            $0.folderURL?.standardizedFileURL.path == project.folderURL?.standardizedFileURL.path
        }) else { return }
        projects.append(project)
        expandedProjectIDs.insert(project.id)
        onStateChanged?()
    }

    /// Inserts a newly started thread at the top of the selected project and marks it selected. One that is there
    /// already is only selected.
    @discardableResult
    func createThread(
        id       : UUID = UUID(),
        in projectID: UUID?,
        title    : String,
        status   : SidebarThreadStatus = .working,
        now      : Date = Date()
    ) -> SidebarThread {
        if let known = projects.lazy.flatMap(\.threads).first(where: { $0.id == id }) {
            selectThread(id)
            return known
        }

        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayTitle = if trimmed.isEmpty {
            "New chat"
        } else if trimmed.count > 44 {
            String(trimmed.prefix(43)) + "…"
        } else {
            trimmed
        }

        let thread = SidebarThread(
            id           : id,
            title        : displayTitle,
            lastMessageAt: now,
            status       : status
        )

        let targetID = projectID ?? draftProjectID ?? projects.first?.id
        if let targetID, let index = projects.firstIndex(where: { $0.id == targetID }) {
            projects[index].threads.insert(thread, at: 0)
            bringBack(targetID)
            expandedProjectIDs.insert(targetID)
            draftProjectID = targetID
        } else {
            let fallback = addProject(name: "General")
            if let index = projects.firstIndex(where: { $0.id == fallback.id }) {
                projects[index].threads.insert(thread, at: 0)
                draftProjectID = fallback.id
            }
        }
        // The new chat that was on screen is this one now.
        if selectedThreadID == nil {
            newChatProjectID = nil
        }
        selectedThreadID = thread.id
        if status == .working {
            shine(on: id, .toChat)
        }
        onStateChanged?()
        return thread
    }

    /// Files `copy`, a chat forked from `origin`, in the same project and selects it.
    func fileFork(
        _ copy  : UUID,
        of origin: UUID
    ) {
        let owner = projects.first { $0.threads.contains { $0.id == origin } }
        let known = owner?.threads.first { $0.id == origin }
        let title = known?.title ?? "New chat"
        createThread(
            id    : copy,
            in    : owner?.id,
            title : title.hasPrefix("Fork of ") ? title : "Fork of \(title)",
            status: .idle
        )
        updateThread(copy) { $0.provider = known?.provider }
    }

    func renameThread(
        _ threadID: UUID,
        to title  : String
    ) {
        updateThread(threadID) { $0.title = title }
        onStateChanged?()
    }

    /// Drops a deleted thread. The selected one leaves its project ready for a new chat.
    func removeThread(_ threadID: UUID) {
        guard let index = projects.firstIndex(where: { $0.threads.contains { $0.id == threadID } }) else { return }

        projects[index].threads.removeAll { $0.id == threadID }
        replies[threadID] = nil
        if selectedThreadID == threadID {
            selectedThreadID = nil
            draftProjectID   = projects[index].id
        }
        onStateChanged?()
    }

    /// `provider` is who answers from now on, when that is known. A chat that goes on comes back from the archive, with
    /// its project.
    func updateStatus(
        _ status    : SidebarThreadStatus,
        for threadID: UUID,
        provider    : ModelProvider? = nil
    ) {
        var before: SidebarThreadStatus?
        updateThread(threadID) { thread in
            before          = thread.status
            thread.status   = status
            thread.provider = provider ?? thread.provider
            if status == .working || status == .waiting {
                thread.isArchived = false
                thread.archivedAt = nil
            }
        }
        if status == .working || status == .waiting, let owner = project(holding: threadID) {
            bringBack(owner.id)
        }
        switch status {
            case .waiting where before != .waiting:
                shine(on: threadID, .toProject, isWarm: true)
            // One that goes on after its question was answered did not begin.
            case .working where before != .working && before != .waiting:
                shine(on: threadID, .toChat)
            case .idle, .working, .finished, .waiting, .error:
                break
        }
        onStateChanged?()
    }

    /// Keeps a chat over the projects, or puts it back in its own.
    func setPinned(
        _ isPinned  : Bool,
        for threadID: UUID
    ) {
        updateThread(threadID) { $0.isPinned = isPinned }
        onStateChanged?()
    }

    /// Puts a chat away, or takes it back. One at work, or that waits for the person, stays where it is seen.
    func setArchived(
        _ isArchived: Bool,
        for threadID: UUID,
        now         : Date = .now
    ) {
        updateThread(threadID) { thread in
            guard !isArchived || thread.canBeArchived else { return }

            thread.isArchived = isArchived
            thread.archivedAt = isArchived ? now : nil
            thread.isPinned   = thread.isPinned && !isArchived
        }
        onStateChanged?()
    }

    /// An answer arrived in `threadID`. The chat on screen needs no sign of it, and another keeps it until opened.
    func noteReply(in threadID: UUID) {
        guard threadID != selectedThreadID else { return }

        updateThread(threadID) { $0.hasUnreadReply = true }
        flashReply(in: threadID)
        shine(on: threadID, .toProject)
        onStateChanged?()
    }

    /// Light that is under way when nobody looks any more is let go, or it would be in the way of the next.
    func takeLight(_ isSeen: Bool) {
        takesLight = isSeen
        if !isSeen, !lights.isEmpty { lights = [] }
    }

    private func readReply() {
        guard selectedContext?.thread.hasUnreadReply == true, let selectedThreadID else { return }

        updateThread(selectedThreadID) { $0.hasUnreadReply = false }
    }

    func flashReply(in threadID: UUID) {
        replies[threadID, default: 0] += 1
    }

    /// A message was sent or received in `threadID`. An older one than the last changes nothing.
    func recordMessage(
        in threadID: UUID,
        at date: Date = Date()
    ) {
        updateThread(threadID) { thread in
            thread.lastMessageAt = max(thread.lastMessageAt, date)
        }
        onStateChanged?()
    }

    /// Restores projects, threads, expansion state, and last valid selection from durable storage.
    func restore(from snapshot: PersistedConversationSnapshot) {
        let restored       = snapshot.restoreSidebarProjects()
        projects           = restored.projects
        expandedProjectIDs = restored.expandedProjectIDs
        newChatProjectID   = snapshot.newThreadProjectID

        if let selected = snapshot.selectedThreadID,
           projects.contains(where: { $0.threads.contains(where: { $0.id == selected }) }) {
            selectedThreadID = selected
        } else if snapshot.unsentThreadID != nil {
            selectedThreadID = nil
        } else {
            selectedThreadID = projects.first?.threads.first?.id
        }

        if let draftID = snapshot.draftProjectID,
           projects.contains(where: { $0.id == draftID }) {
            draftProjectID = draftID
        } else if let owner = selectedContext?.project {
            draftProjectID = owner.id
        } else {
            draftProjectID = projects.first?.id
        }
    }

    /// Exports normalized sidebar state ready to commit inside a `PersistedConversationSnapshot`.
    func exportSnapshotParts() -> (
        projects        : [PersistedConversationSnapshot.ProjectRecord],
        threads         : [PersistedConversationSnapshot.ThreadRecord],
        selectedThreadID: UUID?,
        draftProjectID  : UUID?
    ) {
        let flattened = PersistedConversationSnapshot.fromSidebarProjects(
            projects,
            expandedProjectIDs: expandedProjectIDs
        )
        return (flattened.projects, flattened.threads, selectedThreadID, draftProjectID)
    }

    /// Replaces the approved folder URL for an existing project and persists the updated state.
    func updateFolderURL(
        _ folderURL  : URL,
        for projectID: UUID
    ) {
        guard let index = projects.firstIndex(where: { $0.id == projectID }) else { return }
        let normalized = folderURL.standardizedFileURL
        projects[index].folderURL = normalized
        onStateChanged?()
    }

    /// Evaluates whether a project's approved folder still exists on disk without falling back to `~`.
    func workspaceStatus(
        for projectID: UUID,
        fileManager  : FileManager = .default
    ) -> WorkspaceStatus? {
        guard let project = projects.first(where: { $0.id == projectID }) else { return nil }
        return WorkspaceStatus.evaluate(project.folderURL, fileManager: fileManager)
    }

    /// Evaluates the owning project's folder status for a given thread ID.
    func workspaceStatus(
        forThread threadID: UUID,
        fileManager       : FileManager = .default
    ) -> WorkspaceStatus? {
        guard let owner = projects.first(where: { $0.threads.contains(where: { $0.id == threadID }) }) else {
            return nil
        }
        return WorkspaceStatus.evaluate(owner.folderURL, fileManager: fileManager)
    }

    /// Creates initial sample projects showcasing every thread status until persistence is wired.
    static func makeSampleProjects(
        primaryThreadID: UUID,
        now            : Date = Date()
    ) -> [SidebarProject] {
        [
            SidebarProject(
                name   : "CoCo App",
                threads: [
                    SidebarThread(
                        id           : primaryThreadID,
                        title        : "Transcript & Composer wiring",
                        lastMessageAt: now.addingTimeInterval(-180),
                        status       : .working
                    ),
                    SidebarThread(
                        title        : "Glass droplet animation",
                        lastMessageAt: now.addingTimeInterval(-1_400),
                        status       : .finished,
                        hasUnreadReply: true
                    ),
                    SidebarThread(
                        title        : "Model picker layout",
                        lastMessageAt: now.addingTimeInterval(-7_200),
                        status       : .waiting
                    ),
                ]
            ),
            SidebarProject(
                name   : "Backend Sync",
                threads: [
                    SidebarThread(
                        title        : "Token refresh retry",
                        lastMessageAt: now.addingTimeInterval(-86_400),
                        status       : .error
                    ),
                    SidebarThread(
                        title        : "Archive schema notes",
                        lastMessageAt: now.addingTimeInterval(-172_800),
                        status       : .idle
                    ),
                ]
            ),
        ]
    }

    private func updateThread(
        _ threadID: UUID,
        mutate    : (inout SidebarThread) -> Void
    ) {
        for projectIndex in projects.indices {
            guard let threadIndex = projects[projectIndex].threads.firstIndex(where: { $0.id == threadID }) else {
                continue
            }
            mutate(&projects[projectIndex].threads[threadIndex])
            return
        }
    }
}
