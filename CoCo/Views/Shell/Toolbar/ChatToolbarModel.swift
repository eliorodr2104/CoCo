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

    /// The room left and right of the title for the window's buttons, and for the chat's with the title's own margins.
    private static let trailing = 118 + ChatTitle.leading + ChatTitle.trailing
    private static let windowButtons: CGFloat = 90

    private(set) var git: GitSummary?
    /// How the project's folder was found; nil until it is known, and with no folder.
    private(set) var folderStatus: WorkspaceStatus?
    /// The most the title takes, and what that is to be once the pane is laid out.
    private(set) var titleWidth: CGFloat = 320
    private var nextTitleWidth : CGFloat = 320

    /// How much of `Details` is in the window: what is right of the chat. Read only by their part of the toolbar, as it
    /// changes at each step of their opening.
    var detailsWidth: CGFloat { max(0, windowEdge - paneEdge) }

    /// Where the chat is in the window. As a state of a view it had all of the chat gone through once more at each step.
    @ObservationIgnored
    private(set) var pane = CGRect.zero

    /// The right edges of the window and of the chat in it.
    var windowEdge: CGFloat = 0
    private var paneEdge: CGFloat = 0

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
        self.pane = pane
        if pane.maxX != paneEdge { paneEdge = pane.maxX }
        let room = pane.width - Self.trailing - taken - max(0, Self.windowButtons - pane.minX)
        let step = max(80, (room / 16).rounded(.down) * 16)
        guard step != nextTitleWidth else { return }

        // Not in the middle of a layout: the title would have its width at once, and its item in the toolbar only with the
        // next one. Until then it would stand in the middle of the room it had, and not at the start.
        nextTitleWidth = step
        Task { titleWidth = nextTitleWidth }
    }
}
#endif
