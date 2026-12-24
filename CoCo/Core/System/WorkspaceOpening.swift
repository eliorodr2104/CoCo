#if os(macOS)
import AppKit
import Foundation

/// Seam for system workspace interactions used by the transcript and composer.
protocol WorkspaceOpening: AnyObject {
    @discardableResult
    func open(_ url: URL) -> Bool
    /// Opens the file at `url` on `line`, or just the file where that is not possible.
    @discardableResult
    func open(_ url: URL, line: Int?) -> Bool
    func icon(forFile path: String) -> NSImage
    var reducesMotion: Bool { get }
}

extension WorkspaceOpening {

    @discardableResult
    func open(_ url: URL, line: Int?) -> Bool {
        open(url)
    }

    /// Shows the file at `url` in the Finder without opening it.
    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

/// Default live implementation backed by `NSWorkspace.shared`.
final class SystemWorkspaceOpening: WorkspaceOpening {

    private let workspace: NSWorkspace

    init(workspace: NSWorkspace = .shared) {
        self.workspace = workspace
    }

    /// A file that opening could run is only shown in the Finder, whoever asks: an agent may have written it.
    @discardableResult
    func open(_ url: URL) -> Bool {
        guard !runs(url) else {
            workspace.activateFileViewerSelecting([url])
            return false
        }
        return workspace.open(url)
    }

    /// Only the app that opens the file anyway is asked for the line, so a link never brings up another one.
    @discardableResult
    func open(_ url: URL, line: Int?) -> Bool {
        guard let line, !runs(url),
              let app  = workspace.urlForApplication(toOpen: url),
              let jump = EditorLineJump(file: url, line: line, app: app, bundleID: Bundle(url: app)?.bundleIdentifier),
              jump.run(orElse: { self.open(url) })
        else { return open(url) }

        return true
    }

    private func runs(_ url: URL) -> Bool {
        url.isFileURL && FileReference.runs(url)
    }

    func icon(forFile path: String) -> NSImage {
        NSWorkspace.shared.icon(forFile: path)
    }

    var reducesMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}
#endif
