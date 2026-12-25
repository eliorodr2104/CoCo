#if os(macOS)
import CoreGraphics
import Foundation
import Observation

/// What the chat's header shows beside its title, and whether its project's folder is there. It asks Git and the disk
/// only when told to: nothing here polls.
@Observable
@MainActor
final class ChatToolbarModel {

    /// What the header is asked again for: another chat or project, a turn that ended, the app back in front.
    struct Refresh: Hashable {
        let folder: URL?
        let chat  : UUID?
        let count : Int
    }

    /// The room left and right of the title for the window's buttons and the chat's.
    private static let trailing: CGFloat = 130
    private static let windowButtons: CGFloat = 90

    private(set) var git: GitSummary?
    /// How the project's folder was found; nil until it is known, and with no folder.
    private(set) var folderStatus: WorkspaceStatus?
    /// The most the title takes.
    private(set) var titleWidth: CGFloat = 320

    private let service: GitWorkspaceService
    private var folder : URL?

    init(service: GitWorkspaceService) {
        self.service = service
    }

    func refresh(_ folder: URL?) async {
        if folder != self.folder {
            self.folder  = folder
            git          = nil
            folderStatus = nil
        }
        guard let folder else { return }

        let status = await Self.status(of: folder)
        guard !Task.isCancelled, folder == self.folder else { return }

        folderStatus = status
        let summary = try? await service.summary(at: folder)
        guard !Task.isCancelled, folder == self.folder else { return }

        git = summary
    }

    /// Off the main thread: a folder can be on a disk that takes its time.
    @concurrent
    private nonisolated static func status(of folder: URL) async -> WorkspaceStatus? {
        WorkspaceStatus.evaluate(folder)
    }

    /// Follows the chat's pane, in steps, so that resizing a window does not lay the title out at every point. `taken` is
    /// the room of whatever else came to the toolbar.
    func place(in pane: CGRect, taken: CGFloat = 0) {
        let room = pane.width - Self.trailing - taken - max(0, Self.windowButtons - pane.minX)
        let step = max(80, (room / 16).rounded(.down) * 16)
        if step != titleWidth { titleWidth = step }
    }
}
#endif
