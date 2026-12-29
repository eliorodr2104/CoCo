import SwiftUI

/// What the menu of a project offers.
nonisolated enum SidebarProjectAction: CaseIterable, Sendable {

    case newChat
    case rename
    case pin
    case unpin
    case archive
    case unarchive
    case reveal
    case copyPath
    case remove

    /// In the order of the menu, with a line between groups.
    static func menu(
        for project   : SidebarProject,
        canStartChat  : Bool = true,
        canReveal     : Bool = true,
        canRemove     : Bool = true
    ) -> [[SidebarProjectAction]] {
        [
            canStartChat ? [.newChat] : [],
            // What is put away is not over the others: it is taken back first, as a chat is.
            [.rename] + (project.isArchived ? [.unarchive] : [project.isPinned ? .unpin : .pin, .archive]),
            (canReveal ? [.reveal] : []) + [.copyPath],
            canRemove ? [.remove] : [],
        ]
        .filter { !$0.isEmpty }
    }

    var title: String {
        switch self {
            case .newChat  : "New Chat"
            case .rename   : "Rename"
            case .pin      : "Pin"
            case .unpin    : "Unpin"
            case .archive  : "Archive"
            case .unarchive: "Unarchive"
            case .reveal   : "Reveal in Finder"
            case .copyPath : "Copy Path"
            case .remove   : "Remove Project…"
        }
    }

    var symbol: String {
        switch self {
            case .newChat  : "plus"
            case .rename   : "pencil"
            case .pin      : "pin"
            case .unpin    : "pin.slash"
            case .archive  : "archivebox"
            case .unarchive: "tray.and.arrow.up"
            case .reveal   : "folder"
            case .copyPath : "document.on.document"
            case .remove   : "trash"
        }
    }

    var role: ButtonRole? {
        self == .remove ? .destructive : nil
    }

    func isEnabled(for project: SidebarProject) -> Bool {
        switch self {
            case .archive          : project.canBeArchived
            case .reveal, .copyPath: project.folderURL != nil
            case .newChat, .rename, .pin, .unpin, .unarchive, .remove: true
        }
    }
}
