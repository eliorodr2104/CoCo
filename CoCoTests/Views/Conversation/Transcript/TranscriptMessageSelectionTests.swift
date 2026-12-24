#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Selecting whole messages")
struct TranscriptMessageSelectionTests {

    private let pasteboard = NSPasteboard.withUniqueName()

    /// A question, an answer and another question, laid out in a window that is never shown.
    private func transcript() async throws -> (TranscriptController, NSWindow) {
        let source = InMemoryConversationSource()
        let id     = UUID()
        await source.appendMessage(in: id, authorID: nil, text: "One")
        await source.appendMessage(in: id, authorID: UUID(), text: "Answer")
        await source.appendMessage(in: id, authorID: nil, text: "Two")

        let controller = TranscriptController(source: source, workspace: SystemWorkspaceOpening(), pasteboard: pasteboard)
        let window     = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        controller.scrollView.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView?.addSubview(controller.scrollView)
        controller.open(id)
        for _ in 0 ..< 300 where controller.rows.count(where: { $0.item.messageID != nil }) < 3 {
            try await Task.sleep(for: .milliseconds(10))
        }
        controller.collectionView.layoutSubtreeIfNeeded()
        return (controller, window)
    }

    private func texts(_ controller: TranscriptController) -> [String] {
        controller.selectedBubbleRows.map(\.item.copyText)
    }

    @Test("Select All takes the answers too, and Copy gives them with the rest")
    func selectsAll() async throws {
        let (controller, window) = try await transcript()
        defer {
            window.close()
            pasteboard.releaseGlobally()
        }
        controller.selectAll()
        #expect(texts(controller) == ["One", "Answer", "Two"])
        controller.copySelection()
        #expect(pasteboard.string(forType: .string) == "One\n\nAnswer\n\nTwo")
    }

    @Test("Shift with the arrows goes through the answers, and Space takes one in or out")
    func keyboard() async throws {
        let (controller, window) = try await transcript()
        defer { window.close() }
        let messages = controller.rows.filter { $0.item.messageID != nil }.map(\.item.id)
        try #require(messages.count == 3)

        controller.click(messages[2], modifiers: [])
        controller.extend(by: -1)
        #expect(texts(controller) == ["Answer", "Two"])
        controller.extend(by: -1)
        #expect(texts(controller) == ["One", "Answer", "Two"])

        controller.clearSelections()
        controller.focus(messages[1])
        controller.toggleFocusedBubble()
        #expect(texts(controller) == ["Answer"])
        controller.toggleFocusedBubble()
        #expect(texts(controller).isEmpty)
    }
}
#endif
