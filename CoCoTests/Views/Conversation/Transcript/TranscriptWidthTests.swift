#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("The transcript at another width")
struct TranscriptWidthTests {

    private let source = InMemoryConversationSource()
    private let chat   = UUID()
    private let agent  = UUID()

    /// The chat in a window that is never shown.
    private func open() async -> (TranscriptController, NSWindow) {
        let controller = TranscriptController(source: source, workspace: SystemWorkspaceOpening())
        let window     = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1_000, height: 600), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        controller.scrollView.frame = NSRect(x: 0, y: 0, width: 1_000, height: 600)
        window.contentView?.addSubview(controller.scrollView)
        controller.open(chat)
        await controller.settle()
        return (controller, window)
    }

    private func resize(_ controller: TranscriptController, to width: CGFloat) {
        controller.scrollView.setFrameSize(NSSize(width: width, height: 600))
        controller.collectionView.layoutSubtreeIfNeeded()
    }

    /// Where each row's column begins in the transcript, as it is drawn.
    private func columns(_ controller: TranscriptController) throws -> [CGFloat] {
        try controller.rows.indices.map { index in
            let cell = try #require(controller.collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell)
            let row  = try #require(cell.rowView.row)
            #expect(row.geometry.rowWidth == cell.view.frame.width)
            return cell.view.frame.minX + RowGeometry.column(rowWidth: row.geometry.rowWidth).start
        }
    }

    @Test("As wide a column is only moved to the middle, and stays there when one row of it changes")
    func movesTheColumn() async throws {
        await source.appendMessage(in: chat, authorID: nil, text: "Hello")
        await source.appendMessage(in: chat, authorID: agent, text: "Hi.")
        let (controller, window) = await open()
        defer { window.close() }
        let made = try #require(controller.rows.last?.geometry.rowWidth)

        resize(controller, to: 800)
        #expect(controller.resizeRelayout == nil)
        #expect(controller.rows.allSatisfy { $0.geometry.rowWidth == made })
        let middle = RowGeometry.column(rowWidth: controller.currentWidth).start
        #expect(try columns(controller).allSatisfy { abs($0 - middle) <= 1 })

        // Nothing new: the rows on screen are still the ones made before.
        controller.refresh()
        await controller.settle()
        controller.layout.invalidateLayout()
        controller.collectionView.layoutSubtreeIfNeeded()
        #expect(try columns(controller).allSatisfy { abs($0 - middle) <= 1 })

        await source.appendMessage(in: chat, authorID: agent, text: "And one more.")
        controller.refresh()
        await controller.settle()
        #expect(try columns(controller).allSatisfy { abs($0 - middle) <= 1 })
    }

    @Test("The height of a failure's commands is measured once, and again for another width, style or command")
    func measuresCommandsOnce() async throws {
        let (controller, window) = await open()
        defer { window.close() }

        func failure(_ command: String) -> TranscriptItem {
            TranscriptItem(
                id: .event(UUID()),
                kind: .executionFailed(reason: "Failed", suggestions: [TerminalCommandSuggestion(label: "Sign in", command: command)]),
                date: .now, authorID: nil, continuesGroup: false
            )
        }
        func measure(_ item: TranscriptItem, width: CGFloat) -> CGSize? {
            controller.measureErrorSuggestions(in: [item], width: width)[item.id]
        }

        let first = try #require(measure(failure("codex login"), width: 1_000))
        #expect(first.width == ConversationLayout.columnWidth && first.height >= 56)
        // Another failure with the same command, in as wide a column.
        #expect(measure(failure("codex login"), width: 800) == first)
        #expect(controller.errorSuggestionSizeCache.count == 1)

        #expect(measure(failure("codex login"), width: 400)?.width == RowGeometry.column(rowWidth: 400).width)
        #expect(controller.errorSuggestionSizeCache.count == 2)

        controller.style.customCodePointSize = 30
        await controller.settle()
        #expect(try #require(measure(failure("codex login"), width: 1_000)).height > first.height)
        #expect(controller.errorSuggestionSizeCache.count == 3)

        _ = measure(failure("claude login"), width: 1_000)
        #expect(controller.errorSuggestionSizeCache.count == 4)
    }
}
#endif
