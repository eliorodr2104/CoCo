#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Quoting from the transcript")
struct TranscriptQuotingTests {

    private let agent = UUID()

    /// Three messages laid out in a window that is never shown.
    private func transcript() async throws -> (TranscriptController, NSWindow) {
        let source = InMemoryConversationSource()
        let id     = UUID()
        await source.appendMessage(in: id, authorID: agent, text: "First reply")
        await source.appendMessage(in: id, authorID: nil, text: "My question", quotes: [
            MessageQuote(messageID: UUID(), authorID: agent, text: "a", note: "n"),
            MessageQuote(messageID: UUID(), authorID: nil, text: "b"),
        ])
        await source.appendMessage(in: id, authorID: agent, text: "Second reply")

        let controller = TranscriptController(source: source, workspace: SystemWorkspaceOpening())
        let window     = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed    = false
        controller.scrollView.frame    = NSRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView?.addSubview(controller.scrollView)
        controller.open(id)
        for _ in 0 ..< 300 where controller.rows.filter({ $0.item.messageID != nil }).count < 3 {
            try await Task.sleep(for: .milliseconds(10))
        }
        controller.collectionView.layoutSubtreeIfNeeded()
        return (controller, window)
    }

    @Test("A selection over several messages quotes only the part in the one it is asked of")
    func quotesOnlyThisMessage() async throws {
        let (controller, window) = try await transcript()
        defer { window.close() }
        let messages = controller.rows.indices.filter { controller.rows[$0].item.messageID != nil }
        try #require(messages.count == 3)
        let ids      = messages.map { controller.rows[$0].item.id }

        var quoted : [(quote: MessageQuote, origin: QuoteOrigin?)] = []
        var replies: [MessageQuote] = []
        controller.onQuote = { quoted.append(($0, $1)) }
        controller.onReply = { replies.append($0) }

        let selection = TranscriptSelection(
            anchor: .init(itemID: ids[0], offset: 6),
            focus : .init(itemID: ids[1], offset: 2)
        )
        controller.select(selection)
        #expect(controller.menu(for: ids[0], block: nil, offset: nil)?.items.contains { $0.title == "Quote…" } == true)
        controller.reply(toRow: messages[0])
        #expect(quoted.last?.quote.text == "reply")
        #expect(quoted.last?.quote.authorID == agent)
        let origin = try #require(quoted.last?.origin)
        #expect(origin.lines.count == 1)
        #expect(origin.picture?.size == origin.bounds.size)

        // Not drawn while the card is open, and back when it goes without being saved.
        #expect(controller.drawnSelection(ofRow: messages[0]) == nil)
        #expect(controller.selectedRange(ofRow: messages[0])?.length == 5)
        controller.returnSelection(isQuoted: false)
        #expect(controller.drawnSelection(ofRow: messages[0])?.length == 5)

        controller.reply(toRow: messages[1])
        #expect(quoted.last?.quote.text == "My")
        controller.returnSelection(isQuoted: true)
        #expect(controller.textSelection == nil)

        // A message with nothing selected in it is replied to whole, at once.
        controller.select(selection)
        #expect(controller.menu(for: ids[2], block: nil, offset: nil)?.items.contains { $0.title == "Reply" } == true)
        controller.reply(toRow: messages[2])
        #expect(replies.map(\.text) == ["Second reply"])
        #expect(quoted.count == 2)
    }

    @Test("A sent message has its quotes as the top of its own bubble, and leads to each")
    func showsEveryQuote() async throws {
        let (controller, window) = try await transcript()
        defer { window.close() }
        let row     = try #require(controller.rows.first { !$0.item.quotes.isEmpty })
        let quotes  = row.geometry.quotes
        let surface = row.geometry.surface
        try #require(quotes.count == 2)
        #expect(quotes[0].note != nil)
        #expect(quotes[1].note == nil)
        #expect(quotes[0].band.origin == surface.origin)
        #expect(quotes[0].band.maxY == quotes[1].band.minY)
        #expect(quotes[1].band.maxY + RowGeometry.bubblePadding.height == row.geometry.text.minY)
        #expect(quotes.allSatisfy { $0.band.width == surface.width && $0.bar.minX == row.geometry.text.minX })
        #expect(RowAction.actions(in: row).prefix(2) == [.openQuote(index: 0), .openQuote(index: 1)])
    }
}
#endif
