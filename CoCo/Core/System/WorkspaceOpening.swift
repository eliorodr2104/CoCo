#if os(macOS)
import AppKit
import Foundation

/// Seam for system workspace interactions used by the transcript and composer.
protocol WorkspaceOpening: AnyObject {
    @discardableResult
    func open(_ url: URL) -> Bool
    func icon(forFile path: String) -> NSImage
    var reducesMotion: Bool { get }
}

extension WorkspaceOpening {

    /// Shows the file at `url` in the Finder without opening it.
    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

/// Default live implementation backed by `NSWorkspace.shared`.
final class SystemWorkspaceOpening: WorkspaceOpening {
    init() {}

    @discardableResult
    func open(_ url: URL) -> Bool {
        NSWorkspace.shared.open(url)
    }

    func icon(forFile path: String) -> NSImage {
        NSWorkspace.shared.icon(forFile: path)
    }

    var reducesMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}
#endif
