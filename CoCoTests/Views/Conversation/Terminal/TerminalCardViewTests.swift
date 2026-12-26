#if os(macOS)
import AppKit
import SwiftTerm
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Terminal card over the composer", .serialized, .timeLimit(.minutes(1)))
struct TerminalCardViewTests {

    /// The conversation's pane with the card, and `Details` beside it.
    private struct Stage: View {

        let terminals: TerminalWorkspaceModel
        let scope    : TerminalScope
        let composer : ComposerViewModel
        let diffCard : DiffCardModel
        var width    : CGFloat = 700

        var body: some View {
            HStack(spacing: 0) {
                TerminalCardOverlay(
                    terminals     : terminals,
                    scope         : scope,
                    composer      : composer,
                    quoteCard     : QuoteCardModel(),
                    diffCard      : diffCard,
                    onDocked      : {},
                    onChooseFolder: nil
                )
                .frame(width: width)
                ZStack {
                    if let id = terminals.selectedTerminalID(in: scope), let session = terminals.session(id) {
                        InspectorTerminalPane(session: session, terminals: terminals, onClose: nil)
                    }
                }
                .frame(width: 400)
            }
            .frame(width: 1100, height: 700, alignment: .leading)
            .ignoresSafeArea()
        }
    }

    @Test("A running command goes from the card to the background, back, and to Details as one shell in one view")
    func movesAlive() async throws {
        let bench    = try TerminalBench()
        let model    = TerminalWorkspaceModel(registry: TerminalRegistry(engine: BenchTerminalEngine(home: bench.home)))
        let scope    = TerminalScope(threadID: UUID(), workspaceURL: bench.home)
        let other    = TerminalScope(threadID: UUID(), workspaceURL: bench.home)
        let composer = ComposerViewModel(recipient: "CoCo")
        composer.height = 120
        let diffCard = DiffCardModel()
        let host     = NSHostingView(rootView: Stage(terminals: model, scope: scope, composer: composer, diffCard: diffCard))
        let window   = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1100, height: 700), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView          = host
        defer { window.close() }

        let command = "i=0; while [ $i -lt 2000 ]; do i=$((i+1)); echo tick=$i; sleep 0.02; done"
        await model.runCommand(TerminalCommandSuggestion(label: "Count", command: command), scope: scope, cwd: bench.home)
        let session = try #require(model.cardSession(in: scope) as? SwiftTermSession)
        /// The window is on no screen, and is laid out when asked.
        func wait(sourceLocation: SourceLocation = #_sourceLocation, until isDone: () throws -> Bool) async throws {
            try await TerminalBench.wait(sourceLocation: sourceLocation) {
                host.layoutSubtreeIfNeeded()
                return try isDone()
            }
        }
        let last    = { try TerminalBench.numbers(after: "tick=", in: session).last ?? 0 }
        try await wait { try last() > 5 && session.isAttached }
        let view = try #require(session.attachHostView() as? LocalProcessTerminalView)
        guard case .running(let running) = session.state, let pid = running else { Issue.record("\(session.state)"); return }
        try await wait { view.window === window && window.firstResponder === view }
        // As wide as the composer from the first moment, less the margin beside the text.
        #expect(view.frame.width == ConversationLayout.columnWidth - 12)
        #expect(view.convert(view.bounds, to: nil).minY >= composer.height - ConversationLayout.dockFadeHeight)

        // The composer's growth moves the card, and wraps nothing again.
        composer.height = 200
        try await wait { view.convert(view.bounds, to: nil).minY >= 200 - ConversationLayout.dockFadeHeight }
        #expect(view.frame.width == ConversationLayout.columnWidth - 12)

        /// It is there, where it should be, and counts on.
        func goesOn(isShown: Bool) async throws {
            try await wait { (view.window != nil) == isShown && session.isAttached == isShown }
            let before = try last()
            try await wait { try last() > before + 5 }
            #expect(session.state == .running(pid: pid))
        }
        model.hideCard(in: scope)
        try await goesOn(isShown: false)
        model.reopenBackgroundSession(session.id)
        try await goesOn(isShown: true)

        // One thing at a time over the conversation: the changes put it away, and it closes them.
        diffCard.open { nil }
        try await wait { model.card(in: scope) == nil }
        try await goesOn(isShown: false)
        model.reopenBackgroundSession(session.id)
        try await wait { !diffCard.isOpen }
        try await goesOn(isShown: true)

        // Another chat: out of the window at once, and there again with its own.
        host.rootView = Stage(terminals: model, scope: other, composer: composer, diffCard: diffCard)
        try await goesOn(isShown: false)
        host.rootView = Stage(terminals: model, scope: scope, composer: composer, diffCard: diffCard)
        try await goesOn(isShown: true)

        // The keyboard goes with it, once and to the pane the app has in `Details`.
        window.makeFirstResponder(nil)
        model.dockCardSession(session.id)
        try await wait { view.convert(view.bounds, to: nil).minX >= 700 && window.firstResponder === view }
        #expect(model.awaitsFocus == nil)
        try await goesOn(isShown: true)
        #expect(session.attachHostView() === view)
        // Not one tick was missed or run twice.
        #expect(try TerminalBench.numbers(after: "tick=", in: session) == Array(1 ... (try last())))

        await model.shutdownAll()
        #expect(!TerminalBench.isThere(pid))
    }

    @Test("A card on its way to another width wraps its terminal once, when it was still for a while")
    func settles() async throws {
        let model    = TerminalWorkspaceModel(registry: TerminalRegistry(engine: StubTerminalEngine()))
        let scope    = TerminalScope(threadID: UUID(), workspaceURL: FileManager.default.temporaryDirectory)
        var stage    = Stage(terminals: model, scope: scope, composer: ComposerViewModel(recipient: "CoCo"), diffCard: DiffCardModel())
        let host     = NSHostingView(rootView: stage)
        let window   = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1100, height: 700), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView          = host
        defer { window.close() }

        func terminal(in view: NSView) -> TerminalHostContainerView? {
            view as? TerminalHostContainerView ?? view.subviews.lazy.compactMap(terminal).first
        }
        await model.runCommand(TerminalCommandSuggestion(label: "Run", command: "ls"), scope: scope, cwd: scope.workspaceURL)
        try await TerminalBench.wait {
            host.layoutSubtreeIfNeeded()
            return terminal(in: host)?.frame.width == ConversationLayout.columnWidth - 12
        }
        let view = try #require(terminal(in: host))

        var changes: [(width: CGFloat, at: ContinuousClock.Instant)] = []
        let watch = view.observe(\.frame, options: [.old, .new]) { _, change in
            MainActor.assumeIsolated {
                if let new = change.newValue?.width, new != change.oldValue?.width { changes.append((new, .now)) }
            }
        }
        defer { watch.invalidate() }
        var last = ContinuousClock.now
        for width in stride(from: CGFloat(640), through: 500, by: -10) {
            stage.width   = width
            last          = .now
            host.rootView = stage
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
        try await TerminalBench.wait {
            host.layoutSubtreeIfNeeded()
            return !changes.isEmpty
        }
        try await Task.sleep(for: .milliseconds(200))
        // 8 beside the card on both sides, and the margin before the text.
        #expect(changes.map(\.width) == [500 - 16 - 12])
        #expect(try #require(changes.first).at - last >= SettledRoom<EmptyView>.calm)
        #expect(SettledRoom<EmptyView>.calm == .milliseconds(120))
    }

    @Test("Only the top of its outline moves")
    func shape() {
        let rect = CGRect(x: 10, y: 20, width: 600, height: 360)
        for progress in stride(from: 0.0, through: 1, by: 0.25) {
            let bounds = TerminalCardShape(progress: progress).path(in: rect).boundingRect
            #expect(abs(bounds.minX - rect.minX) < 0.01 && abs(bounds.width - rect.width) < 0.01 && abs(bounds.maxY - rect.maxY) < 0.01)
        }
        #expect(abs(TerminalCardShape(progress: 1).path(in: rect).boundingRect.height - rect.height) < 0.01)
    }
}
#endif
