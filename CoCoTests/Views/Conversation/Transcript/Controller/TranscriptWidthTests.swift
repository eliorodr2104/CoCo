#if os(macOS)
import AppKit
import SwiftUI
import Synchronization
import Testing
@testable import CoCo

@MainActor
@Suite("The transcript at another width")
struct TranscriptWidthTests {

    private let source = InMemoryConversationSource()
    private let chat   = UUID()
    private let agent  = UUID()

    /// Counts the messages it is asked to read.
    private nonisolated final class CountingContent: MessageContentPipeline {

        private let content = MarkdownContent()
        private let reads   = Mutex(0)

        var count: Int { reads.withLock { $0 } }

        func prepare(_ text: String, isOnAccent: Bool) -> PreparedText {
            reads.withLock { $0 += 1 }
            return content.prepare(text, isOnAccent: isOnAccent)
        }
    }

    /// The chat in a window that is never shown.
    private func open(_ content: any MessageContentPipeline = MarkdownContent()) async -> (TranscriptController, NSWindow) {
        let controller = TranscriptController(source: source, workspace: SystemWorkspaceOpening(), pipeline: content)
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

    /// Without the transcript, which is no longer to be laid out once its controller is gone.
    private func close(_ window: NSWindow) {
        window.contentView = nil
        window.close()
    }

    /// Several viewports of messages that wrap, after one tool line.
    private func fillChat() async {
        await source.appendEvent(in: chat, authorID: agent, type: .toolCompleted, summary: "Ran swift test", detail: "All passed")
        for number in 1 ... 20 {
            await source.appendMessage(in: chat, authorID: nil, text: "Question \(number)")
            await source.appendMessage(in: chat, authorID: agent, text: String(repeating: "Answer \(number), with words that wrap. ", count: 12))
        }
    }

    /// Waits for the rows that are only made again once the width rests.
    private func rest(_ controller: TranscriptController) async {
        await controller.settle()
        await controller.resizeRest?.value
        await controller.settle()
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
        defer { close(window) }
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

    @Test("The rows in sight are made for a width that moves and the others once it rests, with the words they had")
    func followsTheEdge() async throws {
        await fillChat()
        let content = CountingContent()
        let (controller, window) = await open(content)
        defer { close(window) }
        let wide  = controller.currentWidth
        let reads = content.count

        resize(controller, to: 500)
        await controller.settle()
        let narrow = controller.currentWidth
        let clip   = controller.scrollView.contentView.bounds
        let shown  = zip(controller.rows, controller.layout.frames).filter { $1.intersects(clip) }.map(\.0)
        #expect(!shown.isEmpty && shown.allSatisfy { $0.geometry.rowWidth == narrow })
        #expect(controller.rows.first?.geometry.rowWidth == wide)
        #expect(controller.isAtBottom)

        await rest(controller)
        #expect(controller.rows.allSatisfy { $0.geometry.rowWidth == narrow })
        #expect(controller.isAtBottom)
        #expect(content.count == reads)
    }

    @Test("At each width a row begins and ends where the column does before it is made for it, with its words in the lines they had")
    func followsAtOnce() async throws {
        await source.appendMessage(in: chat, authorID: nil, text: "Hello")
        await source.appendMessage(in: chat, authorID: agent, text: "Hi.\n\n```swift\nlet a = 1\n```\n\n| A | B |\n| - | - |\n| 1 | 2 |")
        // Too long for the widest column.
        await source.appendEvent(
            in: chat, authorID: agent, type: .toolCompleted,
            summary: "Ran swift test --filter " + String(repeating: "Width", count: 30), detail: "All passed"
        )
        let (controller, window) = await open()
        defer { close(window) }
        let wide = controller.currentWidth

        for width in [500, 420.5, 600, 720, 1_000] as [CGFloat] {
            resize(controller, to: width)
            let column = RowGeometry.column(rowWidth: controller.currentWidth)
            let room   = min(column.width, width - 2 * RowGeometry.columnMargin)
            for (index, made) in controller.rows.enumerated() {
                try #require(made.geometry.rowWidth == wide)
                let cell    = try #require(controller.collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell)
                let view    = cell.rowView
                let row     = try #require(view.row)
                let surface = row.geometry.surface.offsetBy(dx: view.frame.minX, dy: 0)
                #expect(surface.maxX == column.start + room)
                if case .toolRun = row.item.kind {
                    // It is cut there, and the chevron stands after it.
                    let line = row.geometry.blocks[0]
                    #expect(line.maxX == row.geometry.surface.maxX)
                    #expect(view.stacks[0]?.2.size.width == row.geometry.blockTexts[0].width)
                    #expect(view.chevron?.frame == ToolLineMetrics.chevron(in: line).integral)
                }
                guard case .assistantReply = row.item.kind else { continue }

                #expect(surface.minX == column.start)
                for (index, block) in row.text.blocks.enumerated() {
                    let stack = try #require(view.stacks[index])
                    if case .table = block.kind {
                        #expect(stack.2.size.width == room)
                    } else {
                        #expect(stack.2.size.width == made.geometry.blockTexts[index].width)
                    }
                }
                let (block, button) = try #require(view.copyIcons.first)
                #expect(button.frame == RowGeometry.copyControl(in: row.geometry.blocks[block], kind: row.text.blocks[block].kind))
                #expect(row.geometry.blocks[block].maxX == row.geometry.surface.maxX)
            }
        }
    }

    @Test("A table keeps its lines until its row is made for the width, wherever another one would move those below it")
    func keepsItsLines() async throws {
        await source.appendMessage(
            in: chat, authorID: agent,
            text: "| Step | What it does |\n| - | - |\n| One | \(String(repeating: "Words that wrap in a narrow column. ", count: 4)) |\n| Two | Less |"
        )
        let (controller, window) = await open()
        defer { close(window) }
        var followed = 0
        var waited   = 0

        for width in stride(from: 700, through: 320, by: -10) as StrideThrough<CGFloat> {
            resize(controller, to: width)
            let index = try #require(controller.rows.lastIndex { if case .assistantReply = $0.item.kind { true } else { false } })
            let cell  = try #require(controller.collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell)
            let place = try #require(cell.rowView.row?.geometry.blockTexts.first)
            let (_, manager, container) = try #require(cell.rowView.stacks[0])
            manager.ensureLayout(for: container)
            #expect(manager.usedRect(for: container).height.rounded(.up) == place.height)
            if container.size.width == place.width { followed += 1 } else { waited += 1 }
        }
        #expect(followed > 0 && waited > 0)
    }

    @Test("A card another width made lower or higher keeps to the edge of its row that stays where it is")
    func keepsToItsRow() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 60), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { close(window) }
        for (height, isAtEnd, top) in [(42.5, false, 0), (42.5, true, 17), (59.5, true, 0), (77.5, false, 0), (77.5, true, -18)] as [(CGFloat, Bool, CGFloat)] {
            var place: CGRect?
            let host = NSHostingView(rootView: Color.clear.frame(height: height)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0 }
                .keepsToRow(isAtEnd: isAtEnd))
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            #expect(place?.minY == top && place?.width == 100, "\(height) high, at the end: \(isAtEnd)")
        }

        await fillChat()
        let question = AgentInteraction(kind: .question(prompt: "Which one?", detail: nil, options: [], allowsMultipleSelection: false, allowsOther: true))
        await source.appendInteraction(question, in: chat, authorID: agent)
        let (controller, shown) = await open()
        defer { close(shown) }
        func cards() -> [Bool] {
            controller.collectionView.visibleItems().compactMap { ($0 as? TranscriptCell)?.rowView }.filter { $0.shownInteraction != nil }.map(\.isAtEnd)
        }
        // Narrower rows are higher, and the chat goes on to be at its end.
        for width in [500, 480] as [CGFloat] {
            resize(controller, to: width)
            #expect(cards() == [true])
            await controller.settle()
            #expect(cards() == [true])
        }
        controller.scrollView.contentView.scroll(to: NSPoint(x: 0, y: controller.scrollView.contentView.bounds.minY - 60))
        resize(controller, to: 460)
        #expect(cards() == [false])
    }

    @Test("A width that is back before the rows are made for another leaves them made for it")
    func comesBack() async throws {
        await fillChat()
        let (controller, window) = await open()
        defer { close(window) }
        let wide = controller.currentWidth

        resize(controller, to: 500)
        // Until the rows are being made.
        while controller.resizeRelayout != nil { await Task.yield() }
        resize(controller, to: 1_000)
        await rest(controller)
        #expect(controller.rows.allSatisfy { $0.geometry.rowWidth == wide })
    }

    @Test("A card and a failure's commands are as high after the widths before as in a chat opened at the last one")
    func measuresCards() async throws {
        let question = AgentInteraction(kind: .question(
            prompt: "Which callers should I move to the new API?", detail: "The old one stays in place until every caller has moved.",
            options: [.init(id: "1", label: "Every caller", detail: "12 files, in one change that is long enough to wrap"), .init(id: "2", label: "None")],
            allowsMultipleSelection: false, allowsOther: true
        ))
        await source.appendMessage(in: chat, authorID: nil, text: "Move them")
        await source.appendEvent(
            in: chat, authorID: agent, type: .executionFailed, summary: "Codex is signed out.",
            suggestions: [TerminalCommandSuggestion(label: "Sign in", command: "codex login --with-a-key-that-is-long-enough-to-wrap")]
        )
        await source.appendInteraction(question, in: chat, authorID: agent)
        func heights(_ controller: TranscriptController) -> [CGFloat] {
            controller.rows.compactMap { ($0.geometry.interactionCard ?? $0.geometry.errorSuggestions)?.height }
        }

        let (moved, first) = await open()
        defer { close(first) }
        let wide = heights(moved)
        for width in [600, 400, 500, 320] as [CGFloat] {
            resize(moved, to: width)
            await rest(moved)
        }
        #expect(moved.cardHosts?.count == 2)

        let (opened, second) = await open()
        defer { close(second) }
        resize(opened, to: 320)
        opened.open(chat)
        await rest(opened)
        #expect(opened.cardHosts == nil)
        #expect(wide.count == 2 && heights(moved) != wide)
        #expect(heights(moved) == heights(opened))
    }

    @Test("A chat opened before it has a size is whole, and at its end, as soon as it has one")
    func opensBeforeItsSize() async throws {
        await fillChat()
        let controller = TranscriptController(source: source, workspace: SystemWorkspaceOpening())
        let window     = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1_000, height: 600), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        defer { close(window) }
        controller.open(chat)
        await controller.settle()
        try #require(controller.opensAtEnd)

        window.contentView?.addSubview(controller.scrollView)
        resize(controller, to: 1_000)
        await controller.settle()
        #expect(controller.rows.allSatisfy { $0.geometry.rowWidth == controller.currentWidth })
        #expect(controller.isAtBottom)
    }

    @Test("A line out of sight opens all the same")
    func opensOutOfSight() async throws {
        await fillChat()
        let (controller, window) = await open()
        defer { close(window) }
        let line   = try #require(controller.rows.firstIndex { $0.item.disclosure == false })
        let height = controller.rows[line].geometry.height
        try #require(controller.layout.frames[line].maxY < controller.scrollView.contentView.bounds.minY - 600)

        controller.toggle(controller.rows[line].item.id)
        await controller.settle()
        #expect(controller.rows[line].geometry.height > height)
    }

    @Test("The height of a failure's commands is measured once, and again for another width, style or command")
    func measuresCommandsOnce() async throws {
        let (controller, window) = await open()
        defer { close(window) }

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
