#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The row of tabs, in a window that is never shown.
@MainActor
@Suite("Editor tab bar", .serialized, .timeLimit(.minutes(1)))
final class EditorTabBarTests: EditorBench {

    private var strip: NSScrollView? { window.contentView.flatMap { views(NSScrollView.self, under: $0).first } }

    @Test("Tabs that are too many scroll to the one that is shown, and fill the bar again once enough are closed")
    func fillsAgain() async throws {
        let names   = (1...10).map { "File \($0).swift" }
        let project = try ProjectFolder(Dictionary(uniqueKeysWithValues: names.map { ($0, "") }))
        let session = EditorSession(folder: project.root, files: EditorFileStore())
        for name in names.prefix(2) { session.open(project.url(name)) }
        window.setContentSize(CGSize(width: 700, height: 60))
        window.contentView = NSHostingView(rootView: EditorTabBar(session: session, onReveal: { _ in }).frame(width: 700))
        func isFilled() -> Bool {
            window.layoutIfNeeded()
            guard let strip, let content = strip.documentView else { return false }

            // There are 3 points of the band at either end.
            let sight = strip.contentView.bounds
            return (0..<8).contains(sight.width - content.frame.width) && abs(content.frame.midX - sight.midX) < 1
        }
        try await wait(until: isFilled)

        for name in names.dropFirst(2) { session.open(project.url(name)) }
        try await wait {
            window.layoutIfNeeded()
            guard let strip, let content = strip.documentView else { return false }

            return content.frame.width > 1_300 && strip.contentView.bounds.maxX > content.frame.width - 5
        }

        for tab in session.tabs.dropFirst(3) { await session.close(tab.id) }
        #expect(session.tabs.count == 3)
        try await wait(until: isFilled)
    }

    @Test("A file by itself has no tab and leaves its room to the text, but for what there is to do in it")
    func single() async throws {
        let project = try ProjectFolder(["a.txt": "one\ntwo\n", "b.txt": "b\n"])
        let session = EditorSession(folder: project.root, files: EditorFileStore())
        let view    = NSHostingView(rootView: EditorTabBar(session: session, onReveal: { _ in }).frame(width: 700))
        window.contentView = view
        func height() -> CGFloat {
            window.layoutIfNeeded()
            return view.fittingSize.height
        }
        #expect(height() == 0)
        session.open(project.url("a.txt"))
        let document = try #require(session.active)
        try await wait { document.phase == .open }
        #expect(height() == 0 && strip == nil)

        document.activeAgent = { .claudeCode }
        try project.write("one\n2\n", to: "a.txt")
        await document.save()
        try #require(document.offered.count == 1)
        #expect(height() == EditorTabBar.height + 6 && strip == nil)
        document.keepAll()
        #expect(height() == 0)

        session.open(project.url("b.txt"))
        #expect(height() == EditorTabBar.height + 6 && strip != nil)
        await session.close(try #require(session.activeID))
        #expect(height() == 0)
        // SwiftUI takes the view out a moment after its room is gone.
        try await wait { height() == 0 && strip == nil }
    }
}
#endif
