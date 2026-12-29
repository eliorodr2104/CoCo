#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Opening and closing a tool line", .serialized)
struct TranscriptTogglingTests {

    private let source = InMemoryConversationSource()
    private let chat   = UUID()
    private let agent  = UUID()
    private let start  = Date(timeIntervalSince1970: 1_000_000)

    /// A chat longer than the viewport with one tool line in its last turn, in a window that is never shown.
    private func open(
        command: String = "swift test",
        lines  : Int = 8,
        after  : Int = 0
    ) async throws -> (controller: TranscriptController, window: NSWindow, line: TranscriptItem.ID) {
        for number in 1 ... 20 {
            await source.appendMessage(in: chat, authorID: agent, text: "Message \(number), which is long enough to have a line.", createdAt: start)
        }
        await source.appendMessage(in: chat, authorID: nil, text: "Run the tests", createdAt: start + 1)
        await source.appendEvent(in: chat, authorID: agent, type: .executionStarted, timestamp: start + 2)
        await source.appendEvent(
            in: chat, authorID: agent, type: .toolCompleted, summary: "Ran \(command)",
            detail: (1 ... lines).map { "Test \($0) passed" }.joined(separator: "\n"), timestamp: start + 3
        )
        await source.appendMessage(in: chat, authorID: agent, text: "All of them pass.", createdAt: start + 4)
        for number in 0 ..< after {
            await source.appendMessage(in: chat, authorID: agent, text: "And \(number), which comes after.", createdAt: start + 5)
        }
        await source.appendEvent(in: chat, authorID: agent, type: .executionCompleted, timestamp: start + 6)

        let controller = TranscriptController(source: source, workspace: SystemWorkspaceOpening())
        let window     = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        controller.scrollView.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView?.addSubview(controller.scrollView)
        controller.bottomInset = 120
        controller.open(chat)
        await controller.settle()
        let line = try #require(controller.rows.first { $0.item.disclosure != nil }?.item.id)
        try #require(controller.isAtBottom)
        return (controller, window, line)
    }

    private func place(of line: TranscriptItem.ID, in controller: TranscriptController) throws -> Int {
        try #require(controller.rows.firstIndex { $0.item.id == line })
    }

    private func cell(of line: TranscriptItem.ID, in controller: TranscriptController) throws -> TranscriptCell {
        let path = IndexPath(item: try place(of: line, in: controller), section: 0)
        return try #require(controller.collectionView.item(at: path) as? TranscriptCell)
    }

    private func isOpen(_ line: TranscriptItem.ID, in controller: TranscriptController) throws -> Bool? {
        controller.rows[try place(of: line, in: controller)].item.disclosure
    }

    /// How far the row's top is from the viewport's.
    private func height(of line: TranscriptItem.ID, in controller: TranscriptController) throws -> CGFloat {
        controller.layout.frames[try place(of: line, in: controller)].minY - controller.scrollView.contentView.bounds.minY
    }

    /// `point` of the row, in the window.
    private func spot(_ point: CGPoint, of line: TranscriptItem.ID, in controller: TranscriptController) throws -> NSPoint {
        try cell(of: line, in: controller).rowView.convert(point, to: nil)
    }

    private func headerSpot(of line: TranscriptItem.ID, in controller: TranscriptController) throws -> NSPoint {
        let header = try #require(TranscriptRowView.lineFrame(of: controller.rows[place(of: line, in: controller)]))
        return try spot(CGPoint(x: header.maxX - 80, y: header.midY), of: line, in: controller)
    }

    /// The end of the output's first line, and what is empty right of the step's own words.
    private func openSpots(of line: TranscriptItem.ID, in controller: TranscriptController) throws -> (words: NSPoint, beside: NSPoint) {
        let row    = controller.rows[try place(of: line, in: controller)]
        let output = try #require(row.text.blocks.firstIndex { if case .toolOutput = $0.kind { true } else { false } })
        let words  = row.geometry.blockTexts[output]
        return (
            try spot(CGPoint(x: words.minX + 12, y: words.minY + 6), of: line, in: controller),
            // Under the last box, still in the row.
            try spot(CGPoint(x: row.geometry.surface.minX + 4, y: row.geometry.blocks[output].midY), of: line, in: controller)
        )
    }

    /// Presses and lets go on whatever is at `spot` by then, as the window does.
    private func click(_ spot: NSPoint, count: Int, in window: NSWindow) throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try event(type, at: spot, count: count, in: window)
            let hit   = try #require(window.contentView?.hitTest(spot))
            if type == .leftMouseDown { hit.mouseDown(with: event) } else { hit.mouseUp(with: event) }
        }
    }

    private func event(_ type: NSEvent.EventType, at spot: NSPoint, count: Int, in window: NSWindow) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: spot, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: count, pressure: 1
        ))
    }

    // MARK: Clicks

    @Test("Each of a quick series of clicks opens or closes the line, wherever it went, and none selects words", arguments: [false, true])
    func quickClicks(waits: Bool) async throws {
        let (controller, window, line) = try await open()
        defer { window.close() }
        // A reader at the end sees the line go up as it opens, from under the pointer.
        let spot = try headerSpot(of: line, in: controller)

        for count in 1 ... 5 {
            try click(spot, count: count, in: window)
            if waits { await controller.settle() }
            #expect(controller.expanded.contains(line) == (count % 2 == 1))
        }
        await controller.settle()
        #expect(try isOpen(line, in: controller) == true)
        #expect(controller.textSelection?.isEmpty != false)
    }

    @Test("What is empty in an open line closes it, single and double clicked alike")
    func emptySpaceCloses() async throws {
        let (controller, window, line) = try await open()
        defer { window.close() }
        controller.toggle(line)
        await controller.settle()

        let beside = try openSpots(of: line, in: controller).beside
        try click(beside, count: 1, in: window)
        await controller.settle()
        #expect(try isOpen(line, in: controller) == false)

        try click(beside, count: 2, in: window)
        await controller.settle()
        #expect(try isOpen(line, in: controller) == true)
        #expect(controller.textSelection?.isEmpty != false)
    }

    @Test("Words in an open line are there to be selected, and leave it open")
    func wordsSelect() async throws {
        let (controller, window, line) = try await open()
        defer { window.close() }
        controller.toggle(line)
        await controller.settle()

        let words = try openSpots(of: line, in: controller).words
        try click(words, count: 1, in: window)
        await controller.settle()
        #expect(try isOpen(line, in: controller) == true)
        #expect(controller.textSelection?.isEmpty != false)

        try click(words, count: 2, in: window)
        #expect(try isOpen(line, in: controller) == true)
        #expect(controller.textSelection?.isEmpty == false)
    }

    @Test("A press beside the words does not start a selection as it is dragged")
    func dragsNothingFromBeside() async throws {
        let (controller, window, line) = try await open()
        defer { window.close() }
        controller.toggle(line)
        await controller.settle()

        let (words, beside) = try openSpots(of: line, in: controller)
        let view = try cell(of: line, in: controller).rowView
        view.mouseDown(with: try event(.leftMouseDown, at: beside, count: 1, in: window))
        view.mouseDragged(with: try event(.leftMouseDragged, at: words, count: 1, in: window))
        #expect(controller.textSelection?.isEmpty != false)
    }

    @Test("A repository slow to read holds neither the line nor the clicks after")
    func slowHistory() async throws {
        let (controller, window, line) = try await open(command: "git pull")
        defer { window.close() }
        let (reads, reader) = AsyncStream.makeStream(of: Void.self)
        let read = Task { for await _ in reads { break } }
        controller.workingDirectory = { URL(filePath: "/work") }
        controller.gitHistory       = { _ in
            await read.value
            return GitHistory([.init(hash: "abc1234", parents: [], subject: "one", isHead: true)])
        }

        for isOpen in [true, false, true] {
            controller.toggle(line)
            await controller.settle()
            #expect(try self.isOpen(line, in: controller) == isOpen)
        }
        #expect(controller.rows.allSatisfy { !$0.text.blocks.contains { $0.graph != nil } })

        // Its commits come in when they are read.
        reader.finish()
        for _ in 0 ..< 50 where controller.graphs.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        await controller.settle()
        #expect(controller.graphs.isEmpty == false && controller.readingHistories.isEmpty)
    }

    // MARK: Motion

    @Test("A line closed as it opens goes back from what is seen of it, and so do the rows around it", .enabled { await !MotionPreferences.reducesMotion })
    func turnsBackPartway() async throws {
        let (controller, window, line) = try await open()
        defer { window.close() }
        let cell = try cell(of: line, in: controller)

        for isOpening in [true, false, true, false] {
            controller.toggle(line)
            await controller.settle()
            #expect(cell.rowView.chevron?.isOpen == isOpening)
            try await Task.sleep(for: .milliseconds(70))
            // Partway: not where it was, nor where it goes.
            let shift = try #require(cell.slidingShift)
            #expect(abs(shift) > 1 && (shift > 0) == isOpening)
            let angle = try #require(cell.rowView.chevron?.seenAngle)
            #expect(angle < 0 && angle > -.pi / 2)

            let there = try height(of: line, in: controller)
            controller.toggle(line)
            await controller.settle()
            // It sets out from between the two places it can rest at, and from neither.
            let back = try height(of: line, in: controller)
            let from = try #require((cell.view.layer?.animation(forKey: "slide") as? CABasicAnimation)?.fromValue as? CGFloat)
            #expect(back + from > min(there, back) + 1 && back + from < max(there, back) - 1)
            let turn = try #require(cell.rowView.chevron?.turn?.fromValue as? CGFloat)
            #expect(turn < 0 && turn > -.pi / 2)
            #expect(cell.view.layer?.mask == nil || !isOpening)

            try await Task.sleep(for: .milliseconds(400))
            controller.toggle(line)
            await controller.settle()
            try await Task.sleep(for: .milliseconds(400))
            #expect(cell.view.layer?.mask == nil)
            #expect(cell.slidingShift == nil)
        }
    }

    // MARK: Where the reader is

    @Test("The line clicked stays under the pointer as it opens and closes", arguments: [60, 300, 440] as [CGFloat])
    func staysUnderThePointer(from top: CGFloat) async throws {
        let (controller, window, line) = try await open(lines: 60, after: 20)
        defer { window.close() }
        controller.setVisibleTop(controller.layout.frames[try place(of: line, in: controller)].minY - top)
        try #require(!controller.isAtBottom)
        try #require(try abs(height(of: line, in: controller) - top) < 1)

        for isOpen in [true, false, true, false] {
            controller.toggle(line)
            await controller.settle()
            #expect(try self.isOpen(line, in: controller) == isOpen)
            #expect(try abs(height(of: line, in: controller) - top) < 1)
        }
    }

    @Test("Closed from far down, a line comes into view by its top")
    func closesFromFarDown() async throws {
        let (controller, window, line) = try await open(lines: 200, after: 20)
        defer { window.close() }
        controller.setVisibleTop(controller.layout.frames[try place(of: line, in: controller)].minY - 100)
        controller.toggle(line)
        await controller.settle()
        controller.setVisibleTop(controller.visibleTop + 350)

        controller.toggle(line)
        await controller.settle()
        #expect(try abs(height(of: line, in: controller)) < 1)
    }

    @Test("A reader at the end stays there as a line opens and closes")
    func staysAtTheEnd() async throws {
        let (controller, window, line) = try await open()
        defer { window.close() }
        for _ in 0 ..< 4 {
            controller.toggle(line)
            await controller.settle()
            #expect(controller.contentHeight - controller.scrollView.contentView.bounds.maxY < 1)
        }
    }

    @Test("A line higher than the viewport, opened from the end, is read from its top")
    func opensAtItsTop() async throws {
        let (controller, window, line) = try await open(lines: 200)
        defer { window.close() }
        controller.toggle(line)
        await controller.settle()
        #expect(try abs(height(of: line, in: controller)) < 1)
    }
}
#endif
