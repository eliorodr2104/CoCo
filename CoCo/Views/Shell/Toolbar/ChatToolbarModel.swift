#if os(macOS)
import CoreGraphics
import Foundation
import Observation

/// What the chat's header shows beside its title. It asks Git only when told to: nothing here polls.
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
    /// The most the title takes.
    private(set) var titleWidth: CGFloat = 320

    private let service: GitWorkspaceService
    private var folder : URL?

    init(service: GitWorkspaceService) {
        self.service = service
    }

    func refresh(_ folder: URL?) async {
        if folder != self.folder {
            self.folder = folder
            git         = nil
        }
        guard let folder else { return }

        let summary = try? await service.summary(at: folder)
        guard !Task.isCancelled, folder == self.folder else { return }

        git = summary
    }

    /// Follows the chat's pane, in steps, so that resizing a window does not lay the title out at every point.
    func place(in pane: CGRect) {
        let room = pane.width - Self.trailing - max(0, Self.windowButtons - pane.minX)
        let step = max(80, (room / 16).rounded(.down) * 16)
        if step != titleWidth { titleWidth = step }
    }
}
#endif
