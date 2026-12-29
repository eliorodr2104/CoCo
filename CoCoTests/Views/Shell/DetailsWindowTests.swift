#if os(macOS)
import AppKit
import Testing
@testable import CoCo

/// `Details` in the app's own window, with real shells.
@MainActor
@Suite("Details in the window", .serialized, .timeLimit(.minutes(1)))
struct DetailsWindowTests {

    private let home : TerminalBench
    private let bench: ShellBench
    private var model: ShellModel { bench.model }

    init() throws {
        home  = try TerminalBench()
        bench = ShellBench(engine: BenchTerminalEngine(home: home.home))
        ShellBench.openChat(in: home.home, of: bench.model)
    }

    private func views(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }

    /// The row of tabs, looked for only in the toolbar.
    private var strip: NSScrollView? {
        (bench.window.toolbar?.items ?? []).lazy.compactMap(\.view).flatMap(views).compactMap { $0 as? NSScrollView }.first
    }

    /// How wide the tabs are together, with what is before and after them.
    private var tabsWidth: CGFloat { strip?.documentView?.frame.width ?? 0 }

    private var terminals: [TerminalHostContainerView] {
        (bench.window.contentView.map(views) ?? []).compactMap { $0 as? TerminalHostContainerView }
    }

    /// Where the toolbar's items are in the next picture: as soon as Core Animation has what is laid out by then.
    private func itemsOnScreen() async -> [CGRect] {
        await withCheckedContinuation { continuation in
            let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, 3_000_000) { _, _ in
                MainActor.assumeIsolated { continuation.resume(returning: bench.toolbarItems) }
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        }
    }

    @Test("They start empty, get a tab in the toolbar for each thing that is opened, and are empty again without any")
    func tabs() async throws {
        #expect(strip == nil)
        model.showsDetails = true
        try await bench.wait { strip?.window === bench.window }
        #expect(model.changes.openSections.isEmpty && terminals.isEmpty)
        let empty = tabsWidth

        // In the toolbar's own band, over the column.
        let frame = try #require(strip.map { $0.convert($0.bounds, to: nil) })
        #expect(bench.window.frame.height - frame.minY <= 52)
        #expect(frame.minX >= bench.window.frame.width - ChatInspector.width - 8)

        var before = empty
        for section in GitSection.allCases {
            model.changes.select(section)
            try await bench.wait { tabsWidth > before + 20 }
            before = tabsWidth
        }
        model.openNewTerminal()
        try await bench.wait { tabsWidth > before + 20 && terminals.count == 1 }

        let id = try #require(model.selectedTerminalID)
        await model.terminals.terminateSession(id)
        GitSection.allCases.forEach(model.changes.close)
        try await bench.wait { terminals.isEmpty && tabsWidth <= empty }
        #expect(model.changes.section == nil && model.selectedTerminalID == nil && model.showsDetails)

        try await bench.rest()
        model.showsDetails = false
        try await bench.wait { strip == nil }
        await bench.close()
    }

    @Test("As they open and close, the chat's last button goes with the edge of its pane and never ahead of it")
    func way() async throws {
        bench.window.orderFrontRegardless()
        try await bench.wait { bench.toolbarItems.count == 4 }
        try await bench.rest()
        let closed = bench.toolbarItems
        let split  = try #require(bench.window.contentView.map(views)?.lazy.compactMap { $0 as? DetailsSplitView }.first)
        // Read as the split view says that its divider has moved, with nothing else having had a turn: what is on the screen
        // next has them like this, at every step of the way.
        var steps: [(edge: CGFloat, items: [CGRect])] = []
        let observer = NotificationCenter.default.addObserver(forName: NSSplitView.didResizeSubviewsNotification, object: split, queue: nil) { _ in
            MainActor.assumeIsolated {
                let middle = split.arrangedSubviews[0]
                steps.append((middle.convert(middle.bounds, to: nil).maxX, bench.toolbarItems))
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        for isOpen in [true, false] {
            model.showsDetails = isOpen
            let limit = ContinuousClock.now + .milliseconds(700)
            while ContinuousClock.now < limit {
                let items = bench.toolbarItems
                // Nothing is added or taken away: AppKit would move everything else at once for it.
                try #require(items.count == 4)
                let edge = min(bench.window.frame.width - model.toolbar.detailsWidth, closed[2].maxX)
                // One of them can be a frame behind the other.
                #expect(abs(items[2].maxX - edge) < 150, "\(items[2].maxX) at \(edge)")
                #expect(items[0].minX == closed[0].minX)
                try await Task.sleep(for: .milliseconds(5))
            }
            // The toolbar's own room between two items is before the column.
            let end = isOpen ? bench.window.frame.width - ChatInspector.width - 8 : closed[2].maxX
            #expect(abs(bench.toolbarItems[2].maxX - end) <= 1)
        }
        #expect(bench.toolbarItems == closed)
        #expect(Set(steps.map(\.edge)).count > 8, "\(steps.map(\.edge))")
        for (edge, items) in steps {
            try #require(items.count == 4)
            // The context ring beside the edge, or where it is without them; the switcher beside it; `Details` at the window's.
            #expect(abs(items[2].maxX - min(edge - 8, closed[2].maxX)) <= 1, "\(items[2].maxX) at \(edge)")
            #expect(abs(items[2].minX - items[1].maxX - (closed[2].minX - closed[1].maxX)) <= 1, "\(items[1].maxX) at \(edge)")
            #expect(abs(items[3].maxX - closed[3].maxX) <= 1, "\(items[3].maxX) at \(edge)")
        }
        await bench.close()
    }

    @Test("A long name of a chat gets shorter as Details are pulled wider and longer again. All in the toolbar stays in its place beside the column at every step")
    func title() async throws {
        bench.window.orderFrontRegardless()
        let chat = model.sidebar.createThread(id: model.conversation.conversationID, in: nil, title: "Chat", status: .idle)
        model.sidebar.renameThread(chat.id, to: String(repeating: "A name longer than its place ", count: 6))
        model.showsDetails = true
        try await bench.wait { bench.toolbarItems.count == 4 && strip != nil }
        try await bench.rest()

        let split = try #require(bench.window.contentView.map(views)?.lazy.compactMap { $0 as? NSSplitView }.first {
            $0.arrangedSubviews.last?.frame.width == ChatInspector.width
        })
        let start = bench.toolbarItems[0].minX
        let edge  = split.arrangedSubviews[0].frame.width
        let items = bench.toolbarItems
        var widths: Set<CGFloat> = []
        let steps = Array(stride(from: CGFloat(0), through: 300, by: 20))
        for step in steps + steps.reversed() {
            split.setPosition(edge - step, ofDividerAt: 0)
            bench.window.layoutIfNeeded()
            // What is before the column goes with its edge, and what is over it ends where it did.
            let shown = await itemsOnScreen()
            #expect(abs(shown[2].maxX - items[2].maxX + step) <= 1, "Details \(step) wider")
            #expect(abs(shown[3].maxX - items[3].maxX) <= 1, "Details \(step) wider")
            // Long enough for a few pictures.
            try await Task.sleep(for: .milliseconds(20))
            let title = try #require(bench.toolbarItems.first)
            // Its width can have half a point in it.
            #expect(abs(title.minX - start) <= 0.5, "\(title.minX) with Details \(step) wider")
            widths.insert(title.width)
        }
        #expect(widths.count > 10)
        await bench.close()
    }

    @Test("A terminal gets the keyboard as it is opened, chosen again, or asked for while Details are closed")
    func focus() async throws {
        func hasKeyboard(_ id: UUID) -> Bool {
            guard let session = model.terminals.session(id), session.isAttached else { return false }

            return bench.window.firstResponder === session.attachHostView()
        }
        model.showsDetails = true
        model.openNewTerminal()
        try await bench.wait { model.selectedTerminalID.map(hasKeyboard) ?? false }
        let first = try #require(model.selectedTerminalID)

        model.openNewTerminal()
        try await bench.wait { model.selectedTerminalID.map { $0 != first && hasKeyboard($0) } ?? false }

        // Its tab is pressed.
        model.selectedTerminalID = first
        try await bench.wait { hasKeyboard(first) }

        // From the badge, once the column is there again.
        try await bench.rest()
        model.changes.select(.commits)
        model.selectedTerminalID = nil
        model.showsDetails       = false
        try await bench.wait { terminals.isEmpty }
        try await bench.rest()
        #expect(model.hiddenTerminals.count == 2)
        bench.window.makeFirstResponder(nil)
        model.showTerminal(first)
        try await bench.wait { hasKeyboard(first) }
        #expect(model.terminals.awaitsFocus == nil)

        await bench.close()
    }

    @Test("A docked terminal that runs is in the toolbar while Details are closed, and leaves it with its shell")
    func badge() async throws {
        // The project, the mode switcher, the context and Details.
        try await bench.wait { bench.toolbarItems.count == 4 }
        let without = bench.toolbarItems.count
        model.openNewTerminal()
        try await bench.wait { bench.toolbarItems.count == without + 1 }

        let id = try #require(model.hiddenTerminals.first?.id)
        await model.terminals.terminateSession(id)
        try await bench.wait { bench.toolbarItems.count == without }
        await bench.close()
    }
}
#endif
