#if os(macOS)
import AppKit
import Testing
@testable import CoCo

/// Which rows are drawn again as the chat gets another width.
@MainActor
@Suite("Rows that are drawn again")
struct TranscriptRowRedrawTests {

    private let style = TranscriptStyle()
    private let view  = TranscriptRowView(frame: NSRect(x: 0, y: 0, width: 600, height: 200))

    init() {
        view.wantsLayer = true
    }

    private func row(_ item: TranscriptItem, width: CGFloat) async throws -> PreparedRow {
        let result = await RowPreparation.prepare(
            [item], assistantName: "CoCo", width: width, style: style, cache: LayoutMeasurementCache(), pipeline: MarkdownContent()
        )
        return try #require(result.rows.first)
    }

    private func item(_ kind: TranscriptItem.Kind) -> TranscriptItem {
        TranscriptItem(id: .event(UUID()), kind: kind, date: .now, authorID: nil, continuesGroup: false)
    }

    /// Whether showing this has the view drawn again. The view itself never says so in no window, its layer does.
    private func draws(_ row: PreparedRow, style: TranscriptStyle? = nil, selection: NSRange? = nil) throws -> Bool {
        let layer = try #require(view.layer)
        layer.displayIfNeeded()
        try #require(!layer.needsDisplay())
        view.configure(row, style: style ?? self.style, assistantName: "CoCo", avatar: nil, selection: selection)
        return layer.needsDisplay()
    }

    @Test("One that was put in its place for the width already is not drawn again once it is made for it")
    func staysInItsPlace() async throws {
        let short = item(.notice("Short"))
        #expect(try await draws(row(short, width: 600)))
        view.setFrameSize(NSSize(width: 500, height: 200))
        #expect(try await !draws(row(short, width: 500)))
    }

    @Test("One whose words wrap anew is")
    func wrapsAnew() async throws {
        let long = item(.assistantReply(text: String(repeating: "Words that wrap. ", count: 30), isInterrupted: false))
        #expect(try await draws(row(long, width: 600)))
        view.setFrameSize(NSSize(width: 500, height: 200))
        #expect(try await draws(row(long, width: 500)))
        // The same once more, as when another row changes.
        #expect(try await !draws(row(long, width: 500)))
    }

    @Test("Other words, another selection and another look are")
    func saysSomethingElse() async throws {
        let first = item(.notice("Short"))
        #expect(try await draws(row(first, width: 600)))
        #expect(try await draws(row(first, width: 600), selection: NSRange(location: 0, length: 2)))
        #expect(try await draws(row(first, width: 600), style: TranscriptStyle(bodyPointSize: 17)))
        #expect(try await draws(row(item(.notice("Other")), width: 600)))
    }
}
#endif
