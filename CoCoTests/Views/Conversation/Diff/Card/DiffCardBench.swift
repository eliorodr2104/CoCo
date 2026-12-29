#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The diff's glass over a composer, in a window on no screen, with made-up changes: many files that are not
/// committed, one that is staged, and more of them against `main`.
@MainActor
final class DiffCardBench {

    private struct Changes: GitWorkspaceServing {

        /// Each file with as many added lines, by its place in the list.
        static func files(of comparison: GitComparison) -> [(path: String, lines: Int)] {
            switch comparison {
            case .uncommitted: (10 ..< 24).map { ("File\($0).swift", 12) }
            case .staged:      [("Only.swift", 2)]
            case .branch:      (10 ..< 60).map { ("File\($0).swift", $0 == 20 ? 90 : 12) }
            }
        }

        func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace {
            GitWorkspace(rootURL: directoryURL, commonDirURL: directoryURL, branchName: "fix", headCommit: "a", isDetached: false, isUnborn: false)
        }

        func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree] { [] }

        func mainBranch(in workspace: GitWorkspace) async -> String? { "main" }

        func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet {
            let files = Self.files(of: comparison)
            return GitChangeSet(
                comparison  : comparison,
                changes     : files.map { GitFileChange(path: $0.path, oldPath: nil, status: .modified, additions: $0.lines, deletions: 0, isBinary: false) },
                patch       : files.map { file in
                    "diff --git a/\(file.path) b/\(file.path)\n+++ b/\(file.path)\n@@ -1 +1,\(file.lines) @@\n"
                        + String(repeating: "+let value = 0\n", count: file.lines)
                }.joined(),
                isTruncated : false,
                hasConflicts: false
            )
        }

        func history(at directoryURL: URL) async throws(GitError) -> GitHistory { GitHistory([]) }

        func summary(at directoryURL: URL) async throws(GitError) -> GitSummary {
            GitSummary(branch: "fix", files: 0, additions: 0, deletions: 0)
        }

        func add(_ worktree: GitNewWorktree, to workspace: GitWorkspace) async throws(GitError) {}

        func remove(_ worktree: GitWorktree, from workspace: GitWorkspace) async throws(GitError) {}
    }

    private struct Stage: View {

        let card   : DiffCardModel
        let changes: GitChangesViewModel
        let pieces : PieceFlight
        let reducesMotion: Bool

        @State
        private var shelf = CGRect.zero

        var body: some View {
            Color.clear
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("composer")) } action: { shelf = $0 }
                .overlay(alignment: .topLeading) { DiffCardView(model: card, changes: changes, pieces: pieces, shelf: $shelf) }
                .coordinateSpace(.named("composer"))
                .frame(height: 80)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.horizontal, 40)
                .ignoresSafeArea()
                .environment(\._accessibilityReduceMotion, reducesMotion)
        }
    }

    let card    = DiffCardModel()
    let changes = GitChangesViewModel(service: Changes())
    let window  : NSWindow
    private let host: NSView

    init(height: CGFloat = 700, reducesMotion: Bool = false) async throws {
        host   = NSHostingView(rootView: Stage(card: card, changes: changes, pieces: PieceFlight(), reducesMotion: reducesMotion))
        window = NSWindow(contentRect: CGRect(x: -6000, y: -6000, width: 700, height: height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView          = host
        // On no screen, but there: what is pressed in one that is not does not know of it.
        window.orderFrontRegardless()
        changes.load(directoryURL: URL(filePath: "/nowhere"))
        try await wait { !self.changes.isLoading }
    }

    /// The window is on no screen, and is laid out when asked.
    func wait(
        for seconds   : Double = 5,
        sourceLocation: SourceLocation = #_sourceLocation,
        until isDone  : () throws -> Bool
    ) async throws {
        let end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end {
            host.layoutSubtreeIfNeeded()
            if try isDone() { return }
            try await Task.sleep(for: .milliseconds(4))
        }
        Issue.record("Not in time", sourceLocation: sourceLocation)
    }

    /// Looks at every step of the time to come.
    func watch(for seconds: Double, _ look: () -> Void) async throws {
        let end = ContinuousClock.now + .seconds(seconds)
        try await wait(for: seconds + 5) {
            look()
            return ContinuousClock.now > end
        }
    }

    /// Until the lines of `path` are open, or closed, and nothing has moved for a while, however busy the machine is.
    func rest(on path: String, isOpen: Bool = true, _ look: () -> Void = {}) async throws {
        var last : [CGFloat] = []
        var since = ContinuousClock.now
        try await wait(for: 20) {
            look()
            let now = [list?.contentView.bounds.minY, list?.documentView?.frame.height, top(of: path), shown(of: path)].map { $0 ?? -1 }
            if now != last { (last, since) = (now, .now) }
            return (lines(of: path) != nil) == isOpen && changes.selectedPath == path && since.duration(to: .now) > .milliseconds(300)
        }
    }

    /// From words at the top of the window, or from nowhere.
    func open(fromWords: Bool = true) {
        card.open { fromWords ? QuoteOrigin(lines: [CGRect(x: 500, y: 10, width: 80, height: 17)]) : nil }
    }

    private func views<Kind: NSView>(_ kind: Kind.Type, in view: NSView) -> [Kind] {
        ((view as? Kind).map { [$0] } ?? []) + view.subviews.flatMap { views(kind, in: $0) }
    }

    /// Where the card's content is, from the top left corner of the window.
    var content: CGRect? {
        views(OutsideDismissal.Watcher.self, in: host).first.flatMap { $0.globalFrame(of: $0.bounds) }
    }

    /// The lines of a file, and where they are.
    func lines(of path: String) -> DiffTextView? {
        views(DiffTextView.self, in: host).first { $0.document?.path == path }
    }

    func top(of path: String) -> CGFloat? {
        lines(of: path).flatMap { $0.globalFrame(of: $0.bounds)?.minY }
    }

    /// How much of its lines is not cut.
    func shown(of path: String) -> CGFloat? {
        lines(of: path).map { min($0.visibleRect.height, $0.bounds.height) }
    }

    var list: NSScrollView? {
        views(NSScrollView.self, in: host).first
    }

    /// Presses the window at a height from its top.
    func press(at y: CGFloat) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSEvent.mouseEvent(
                with           : type,
                location       : CGPoint(x: 200, y: window.frame.height - y),
                modifierFlags  : [],
                timestamp      : ProcessInfo.processInfo.systemUptime,
                windowNumber   : window.windowNumber,
                context        : nil,
                eventNumber    : 0,
                clickCount     : 1,
                pressure       : 1
            ).map(window.sendEvent)
        }
    }
}
#endif
