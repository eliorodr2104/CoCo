import Foundation
#if os(macOS)
import AppKit
#endif

/// What can be done with a whole project. Its chats, their drafts and what is selected stay as they are.
extension SidebarViewModel {

    // MARK: Name

    func beginRenaming(_ projectID: UUID) {
        guard projects.contains(where: { $0.id == projectID }) else { return }

        renamingProjectID = projectID
    }

    /// Puts the field away. `name` is nil when the project keeps the one it had.
    func endRenaming(
        _ projectID: UUID,
        as name    : String?
    ) {
        // Another project's field may be there by now.
        if renamingProjectID == projectID { renamingProjectID = nil }
        if let name { renameProject(projectID, to: name) }
    }

    /// A project is never without a name: one of spaces changes nothing.
    func renameProject(
        _ projectID: UUID,
        to name    : String
    ) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = projects.firstIndex(where: { $0.id == projectID }),
              projects[index].name != name else { return }

        projects[index].name = name
        onStateChanged?()
    }

    // MARK: Place

    /// Keeps a project over the others, or puts it back where it was. The order they are saved in never changes.
    func setPinned(
        _ isPinned           : Bool,
        forProject projectID: UUID
    ) {
        guard let index = projects.firstIndex(where: { $0.id == projectID }),
              !projects[index].isArchived || !isPinned else { return }

        projects[index].isPinned = isPinned
        onStateChanged?()
    }

    /// Puts a project away with its chats, or takes it back. One with a chat at work, or that waits for the person,
    /// stays where it is seen.
    func setArchived(
        _ isArchived         : Bool,
        forProject projectID: UUID,
        now                  : Date = .now
    ) {
        guard let index = projects.firstIndex(where: { $0.id == projectID }),
              !isArchived || projects[index].canBeArchived else { return }

        var project        = projects[index]
        project.isArchived = isArchived
        project.archivedAt = isArchived ? now : nil
        project.isPinned   = project.isPinned && !isArchived
        projects[index]    = project
        onStateChanged?()
    }

    /// Something goes on in a project, so it is not put away any more.
    func bringBack(_ projectID: UUID) {
        guard projects.contains(where: { $0.id == projectID && $0.isArchived }) else { return }

        setArchived(false, forProject: projectID)
    }

    // MARK: Folder

    #if os(macOS)
    func copyPath(
        ofProject projectID: UUID,
        to pasteboard      : NSPasteboard = .general
    ) {
        guard let folder = projects.first(where: { $0.id == projectID })?.folderURL else { return }

        pasteboard.clearContents()
        pasteboard.setString(folder.standardizedFileURL.path, forType: .string)
    }
    #endif
}
