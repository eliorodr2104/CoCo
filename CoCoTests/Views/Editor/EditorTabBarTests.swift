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
        session.open(project.url(names[0]))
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

        for name in names.dropFirst() { session.open(project.url(name)) }
        try await wait {
            window.layoutIfNeeded()
            guard let strip, let content = strip.documentView else { return false }

            return content.frame.width > 1_300 && strip.contentView.bounds.maxX > content.frame.width - 5
        }

        for tab in session.tabs.dropFirst(3) { await session.close(tab.id) }
        #expect(session.tabs.count == 3)
        try await wait(until: isFilled)
    }
}
#endif
