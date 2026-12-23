import AppKit
import Testing
@testable import CoCo

struct TranscriptRowTests {

    @Test("A file's link becomes one chip, and copies as its words")
    func chips() throws {
        let block = try #require(MarkdownRendering.blocks("See [the row](Views/Row.swift:42) and `run()`.").first)
        #expect(block.inlineSurfaces.map(\.isFile) == [true, false])
        #expect(PreparedText.plain(block.string) == "See the row:42 and run().")

        let web = try #require(MarkdownRendering.blocks("[site](https://example.com)").first)
        #expect(web.inlineSurfaces.isEmpty)
    }

    @Test("Only what a growing answer gained comes in")
    func arrivals() throws {
        func text(_ markdown: String) -> PreparedText { PreparedText(blocks: MarkdownRendering.blocks(markdown)) }

        let grown = try #require(TranscriptRowView.arrival(from: text("One two"), to: text("One two three")))
        #expect(grown == (0, 7))
        let block = try #require(TranscriptRowView.arrival(from: text("One"), to: text("One\n\nTwo")))
        #expect(block == (1, 0))
        #expect(TranscriptRowView.arrival(from: text("One two"), to: text("One")) == nil)
    }

    #if DEBUG
    @Test("The sample chat lays out in a narrow column: long code stays in its box, and a denial says so once")
    func layout() async throws {
        let source = InMemoryConversationSource()
        let chat   = UUID()
        let sample = await DebugShowcase.fill(source, in: chat)
        let asked  = try #require(sample.interactions.last)
        await source.appendInteraction(
            AgentInteraction(
                id         : asked.id,
                kind       : asked.kind,
                resolution : .denied(optionID: "deny", label: "Deny"),
                isCollapsed: true,
                createdAt  : asked.createdAt
            ),
            in: chat, authorID: UUID()
        )
        let items  = ConversationProjection.project(try await TranscriptWindow.opening(chat, around: nil, from: source))
        let width  = CGFloat(420)
        let result = await RowPreparation.prepare(
            items, assistantName: "CoCo", width: width, style: TranscriptStyle(),
            cache: LayoutMeasurementCache(), pipeline: MarkdownContent()
        )
        let column = RowGeometry.column(rowWidth: width)
        var codes  = 0
        for row in result.rows {
            for (block, frame) in zip(row.text.blocks, row.geometry.blocks) where block.isCompleteCode {
                codes += 1
                #expect(frame.maxX <= column.start + column.width)
            }
        }
        #expect(codes == 2)
        #expect(result.rows.contains { $0.text.string.hasPrefix("Denied  git commit") })
        #expect(result.rows.contains { $0.text.string.hasPrefix("Answered Only the synchronous ones") })
        #expect(items.filter(\.isRunningTools).count == 1)
    }
    #endif
}
