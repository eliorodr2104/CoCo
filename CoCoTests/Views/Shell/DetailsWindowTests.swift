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
        // The project, the context and Details.
        try await bench.wait { bench.toolbarItems.count == 3 }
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
