#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The project's files in the sidebar, in a window that is never shown.
@MainActor
@Suite("Project files in the sidebar", .serialized, .timeLimit(.minutes(1)))
struct FileTreeViewTests {

    private static let height: CGFloat = 600

    private let project: ProjectFolder
    private let session: EditorSession
    private let window : NSWindow

    init() throws {
        var files = Dictionary(uniqueKeysWithValues: (1...120).map { ("File \($0).swift", "") })
        files["Deep/In/Here/hidden away.swift"] = ""
        project = try ProjectFolder(files)
        session = EditorSession(folder: project.root, files: EditorFileStore())
        window  = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 272, height: Self.height), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
    }

    private final class FrontWindow: NSWindow {

        override var isKeyWindow : Bool { true }
        override var canBecomeKey: Bool { true }
    }

    private func show(in window: NSWindow? = nil) {
        (window ?? self.window).contentView = NSHostingView(
            rootView: FileTreeView(
                session       : session,
                project       : "Notes",
                toolbar       : ChatToolbarModel(service: GitWorkspaceService()),
                onOpen        : { session.open($0, isTransient: $1) },
                onReveal      : { _ in },
                onChooseFolder: {}
            )
        )
    }

    private var list: NSScrollView? { list(in: window) }

    private func list(in window: NSWindow) -> NSScrollView? {
        func find(_ view: NSView) -> NSScrollView? { view as? NSScrollView ?? view.subviews.lazy.compactMap(find).first }
        return window.contentView.flatMap(find)
    }

    private var offset: CGFloat { list?.contentView.bounds.minY ?? -1 }

    private func scroll(to offset: CGFloat) throws {
        let list = try #require(list)
        list.contentView.scroll(to: CGPoint(x: 0, y: offset))
        list.reflectScrolledClipView(list.contentView)
    }

    /// Where a file is under the top of what can be seen.
    private func place(of name: String, in window: NSWindow? = nil) throws -> CGFloat {
        let index = try #require(session.tree.rows.firstIndex { $0.node.name == name })
        return SidebarRow.headerHeight + (CGFloat(index) + 0.5) * FileTreeRowView.height - (list(in: window ?? self.window)?.contentView.bounds.minY ?? 0)
    }

    private func wait(in window: NSWindow? = nil, sourceLocation: SourceLocation = #_sourceLocation, until isDone: () throws -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while try !isDone() {
            try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
            (window ?? self.window).contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test("A file has the light of its agent, and a closed folder that of the last one in it")
    func lights() {
        func row(_ path: String, isFolder: Bool = false, isExpanded: Bool = false) -> FileTreeRow {
            FileTreeRow(node: FileTreeNode(path: path, name: "", isFolder: isFolder, isHidden: false), trunks: [], isExpanded: isExpanded)
        }
        let first  = HunkGlow.Light(provider: .codex, number: 1)
        let last   = HunkGlow.Light(provider: .claudeCode, number: 2)
        let lights = ["/p/App/a.swift": last, "/p/App/In/b.swift": first]
        #expect(FileTreeView.light(of: row("/p/App/a.swift"), among: lights) == last)
        #expect(FileTreeView.light(of: row("/p/App/c.swift"), among: lights) == nil)
        #expect(FileTreeView.light(of: row("/p/App", isFolder: true), among: lights) == last)
        #expect(FileTreeView.light(of: row("/p/App/In", isFolder: true), among: lights) == first)
        // Open, its files have them.
        #expect(FileTreeView.light(of: row("/p/App", isFolder: true, isExpanded: true), among: lights) == nil)
        // It only begins like the other.
        #expect(FileTreeView.light(of: row("/p/Ap", isFolder: true), among: lights) == nil)
    }

    @Test("Put away and back again, the list is where it was, with the same folders open")
    func staysInPlace() async throws {
        show()
        try await wait { session.tree.phase == .ready && (list?.documentView?.frame.height ?? 0) > 3_000 }
        session.tree.toggle(try #require(session.tree.rows.first).node)
        try await wait { session.tree.rows.contains { $0.node.name == "In" } }
        try await Task.sleep(for: .milliseconds(400))
        try scroll(to: 900)
        try await wait { session.tree.offset == 900 }

        window.contentView = NSView()
        try await Task.sleep(for: .milliseconds(100))
        #expect(session.tree.offset == 900)
        show()
        try await wait { offset == 900 }
        #expect(session.tree.rows.contains { $0.node.name == "In" })
        window.close()
    }

    @Test("One click glances at a file in the tab of the one before, and two have it stay")
    func clicks() async throws {
        let window = FrontWindow(contentRect: CGRect(x: -6000, y: -6000, width: 272, height: Self.height), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        show(in: window)
        window.orderFrontRegardless()
        try await wait(in: window) { session.tree.phase == .ready && session.tree.rows.count > 100 }
        try await Task.sleep(for: .milliseconds(200))

        func click(_ name: String, times: Int = 1) throws {
            let top   = window.contentView?.safeAreaInsets.top ?? 0
            let point = CGPoint(x: 120, y: Self.height - top - (try place(of: name, in: window)))
            for count in 1...times {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    // By way of the queue, as real ones come: the row asks the app for the event it is at.
                    NSApp.postEvent(try #require(NSEvent.mouseEvent(
                        with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1
                    )), atStart: false)
                }
            }
        }
        let names = session.tree.rows.filter { !$0.node.isFolder }.prefix(4).map(\.node.name)
        try click(names[0])
        try await wait(in: window) { session.tabs.map(\.name) == [names[0]] && session.transientID != nil }
        try await Task.sleep(for: .milliseconds(600))
        try click(names[1])
        try await wait(in: window) { session.tabs.map(\.name) == [names[1]] && session.transientID != nil }
        try await Task.sleep(for: .milliseconds(600))
        try click(names[1], times: 2)
        try await wait(in: window) { session.tabs.map(\.name) == [names[1]] && session.transientID == nil }
        try await Task.sleep(for: .milliseconds(600))
        try click(names[2])
        try await wait(in: window) { session.tabs.map(\.name) == [names[1], names[2]] && session.transientID == session.activeID }

        // Two clicks on one that is not open: it has a tab of its own, and the glance before keeps its own.
        try await Task.sleep(for: .milliseconds(600))
        try click(names[3], times: 2)
        try await wait(in: window) { session.tabs.map(\.name) == [names[1], names[2], names[3]] }
        #expect(session.active?.name == names[3] && session.transientID == session.tabs[1].id)
        try await Task.sleep(for: .milliseconds(600))
        try click(names[0])
        try await wait(in: window) { session.tabs.map(\.name) == [names[1], names[0], names[3]] }
        #expect(session.transientID == session.activeID)

        // A folder folds once for one click, and back for the second.
        let folder = try #require(session.tree.rows.first { $0.node.isFolder })
        try await Task.sleep(for: .milliseconds(600))
        try click(folder.node.name)
        try await wait(in: window) { session.tree.rows.first { $0.id == folder.id }?.isExpanded == true }
        try await Task.sleep(for: .milliseconds(600))
        try click(folder.node.name, times: 2)
        try await Task.sleep(for: .milliseconds(300))
        #expect(session.tree.rows.first { $0.id == folder.id }?.isExpanded == true)
        #expect(session.tabs.count == 3)
    }

    @Test("It goes to a file that is opened out of sight, and stays where it is for one in sight")
    func goesToAFile() async throws {
        show()
        try await wait { session.tree.phase == .ready && (list?.documentView?.frame.height ?? 0) > 3_000 }
        #expect(try place(of: "File 118.swift") > Self.height)
        session.open(project.url("File 118.swift"))
        try await wait { try (0...Self.height).contains(place(of: "File 118.swift")) }
        try await Task.sleep(for: .milliseconds(400))
        #expect(try (0...Self.height).contains(place(of: "File 118.swift")))
        let place = offset
        #expect(place > 0)

        session.open(project.url("File 117.swift"))
        try await wait { session.active?.name == "File 117.swift" && session.active?.phase == .open }
        try await Task.sleep(for: .milliseconds(400))
        #expect(offset == place && session.tree.revealed == nil)

        // The folders it is in open for it.
        session.open(project.url("Deep/In/Here/hidden away.swift"))
        try await wait { session.tree.rows.contains { $0.node.name == "hidden away.swift" } }
        try await wait { try (0...Self.height).contains(self.place(of: "hidden away.swift")) }
        window.close()
    }
}
#endif
