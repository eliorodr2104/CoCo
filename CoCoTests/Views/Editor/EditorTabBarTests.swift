#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The row of tabs, in a window that is never shown.
@MainActor
@Suite("Editor tab bar", .serialized, .timeLimit(.minutes(1)))
final class EditorTabBarTests: EditorBench {

    /// What is under the bar, as the text is.
    private struct Below: NSViewRepresentable {

        let view: NSView

        func makeNSView(context: Context) -> NSView { view }
        func updateNSView(_ nsView: NSView, context: Context) {}
    }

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
        let below   = NSView()
        let view    = NSHostingView(rootView: VStack(spacing: 0) {
            EditorTabBar(session: session, onReveal: { _ in })
            Below(view: below)
        }.frame(width: 700, height: 300))
        window.setContentSize(CGSize(width: 700, height: 300))
        window.contentView = view
        /// Where the text begins, as it is seen.
        func height() -> CGFloat {
            window.layoutIfNeeded()
            return 300 - below.convert(below.bounds, to: nil).height
        }
        #expect(height() == 0)
        session.open(project.url("a.txt"))
        let document = try #require(session.active)
        try await wait { document.phase == .open }
        #expect(height() == 0 && strip == nil)

        // It comes and goes by way of every height between, and at once with Reduce Motion.
        func settle(at end: CGFloat) async throws {
            var between = 0
            try await wait {
                let now = height()
                if now > 0.5, now < EditorTabBar.height + 5.5 { between += 1 }
                return abs(now - end) < 0.1
            }
            #expect((between > 0) != MotionPreferences.reducesMotion)
        }
        let full = EditorTabBar.height + 6
        document.activeAgent = { .claudeCode }
        try project.write("one\n2\n", to: "a.txt")
        await document.save()
        try #require(document.offered.count == 1)
        try await settle(at: full)
        #expect(strip == nil)
        document.keepAll()
        try await settle(at: 0)

        session.open(project.url("b.txt"))
        try await settle(at: full)
        #expect(strip != nil)
        await session.close(try #require(session.activeID))
        try await settle(at: 0)
        // SwiftUI takes the view out a moment after its room is gone.
        try await wait { height() == 0 && strip == nil }
    }
}
#endif
