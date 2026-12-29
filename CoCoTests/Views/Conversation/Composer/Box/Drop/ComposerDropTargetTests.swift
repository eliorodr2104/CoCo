import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Composer drop target")
struct ComposerDropTargetTests {

    @Test("A file dropped anywhere on the composer is attached, and the pointer never sees the target")
    func attachesFiles() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let file = URL(fileURLWithPath: "/tmp/notes.md")
        pasteboard.writeObjects([file as NSURL])

        let view = ComposerDropTarget.Catcher(frame: CGRect(x: 0, y: 0, width: 600, height: 84))
        var isOverGlass = false
        var attached: [AttachmentSource] = []
        view.onMove = { _ in isOverGlass }
        view.onDrop = { sources, _ in attached += sources }

        let drag = FakeDrag(pasteboard)
        #expect(view.draggingEntered(drag) == [])
        #expect(!view.performDragOperation(drag))
        #expect(attached.isEmpty)

        isOverGlass = true
        #expect(view.draggingUpdated(drag) == .copy)
        #expect(view.performDragOperation(drag))
        guard case .file(let url) = attached.first else {
            Issue.record("Nothing was attached")
            return
        }
        #expect(url.path == file.path)
        #expect(view.hitTest(CGPoint(x: 10, y: 10)) == nil)
    }

    @Test("A drop with nothing to attach is refused")
    func refusesTheRest() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("text", forType: .string)

        let view = ComposerDropTarget.Catcher()
        view.onMove = { _ in true }
        #expect(!view.performDragOperation(FakeDrag(pasteboard)))
    }

    @Test("The target lies over the text field, which would take a file's name as text and end the drag")
    func liesOverTheField() async throws {
        let composer = ConversationComposer(
            viewModel             : ComposerViewModel(recipient: "CoCo"),
            sendsWithCommandReturn: false,
            onSend                : {},
            onStop                : {},
            onAttach              : { _ in }
        )
        let host = NSHostingView(rootView: composer.frame(width: 700, height: 400))
        host.frame = CGRect(x: 0, y: 0, width: 700, height: 400)
        host.layoutSubtreeIfNeeded()

        // Back to front, the order AppKit looks for a destination in, reversed.
        func views(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
        let order  = views(in: host)
        let field  = try #require(order.firstIndex { $0 is ComposerTextView })
        let target = try #require(order.firstIndex { $0 is ComposerDropTarget.Catcher })
        #expect(target > field)
    }
}
