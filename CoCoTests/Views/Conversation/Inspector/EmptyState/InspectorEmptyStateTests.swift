#if os(macOS)
import AppKit
import Observation
import SwiftUI
import Testing
@testable import CoCo

/// `Details` before anything is open in them, pressed with a pointer.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct InspectorEmptyStateTests {

    /// Nothing changed in it, if it is one.
    private struct Repository: GitWorkspaceServing {

        let exists: Bool

        func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace {
            guard exists else { throw .notRepository }

            return GitWorkspace(rootURL: directoryURL, commonDirURL: directoryURL, branchName: "main", headCommit: "a", isDetached: false, isUnborn: false)
        }

        func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree] { [] }

        func mainBranch(in workspace: GitWorkspace) async -> String? { "main" }

        func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet {
            GitChangeSet(comparison: comparison, changes: [], patch: "", isTruncated: false, hasConflicts: false)
        }

        func history(at directoryURL: URL) async throws(GitError) -> GitHistory { GitHistory([]) }

        func summary(at directoryURL: URL) async throws(GitError) -> GitSummary {
            GitSummary(branch: "main", files: 0, additions: 0, deletions: 0)
        }

        func add(_ worktree: GitNewWorktree, to workspace: GitWorkspace) async throws(GitError) {}

        func remove(_ worktree: GitWorktree, from workspace: GitWorkspace) async throws(GitError) {}
    }

    @Observable
    final class Dock {

        var terminals     : [StubTerminalSession] = []
        var selected      : UUID?
        var foldersChosen = 0

        /// As the window does it: docked, and looked at.
        func add() {
            let session = StubTerminalSession(scope: TerminalScope(threadID: UUID()))
            terminals.append(session)
            selected = session.id
        }
    }

    private struct Stage: View {

        let changes: GitChangesViewModel
        @Bindable
        var dock   : Dock

        var body: some View {
            ChatInspector(
                changes           : changes,
                card              : DiffCardModel(),
                onOpen            : { _ in },
                onReveal          : { _ in },
                onOpenWorktree    : { _ in },
                isInUse           : { _ in false },
                onChooseFolder    : { dock.foldersChosen += 1 },
                dockedTerminals   : dock.terminals,
                selectedTerminalID: $dock.selected,
                onNewTerminal     : dock.add
            )
        }
    }

    /// A column out of sight, in a window that takes events.
    private final class Bench {

        let changes: GitChangesViewModel
        let dock   = Dock()
        let window : NSWindow

        init(isRepository: Bool = true) {
            changes = GitChangesViewModel(service: Repository(exists: isRepository))
            window  = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 360, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: Stage(changes: changes, dock: dock))
            host.sizingOptions = []
            window.contentView = host
            window.setFrameOrigin(CGPoint(x: -6000, y: -3000))
            window.orderFrontRegardless()
        }

        func rest() async throws {
            for _ in 0 ..< 15 {
                window.contentView?.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(20))
            }
        }

        func load() async throws {
            changes.load(directoryURL: URL(filePath: "/nowhere"))
            try await rest()
            #expect(!changes.isLoading)
        }

        private func press(at point: CGPoint) throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                )))
            }
        }

        /// Presses all over the column, from its top and from the left. Gives what each card opened, in the order they
        /// are met, and closes it again.
        func pressEverywhere() async throws -> [InspectorCard] {
            var opened: [InspectorCard] = []
            for y in stride(from: window.frame.height - 10, to: 0, by: -20) {
                // Both columns of cards, and the middle, where the button under them is.
                for x in [0.3, 0.5, 0.7] {
                    try press(at: CGPoint(x: window.frame.width * x, y: y))
                    let card: InspectorCard
                    if let section = changes.section {
                        #expect(changes.openSections == [section] && dock.terminals.isEmpty)
                        card = .section(section)
                        changes.close(section)
                    } else if let terminal = dock.terminals.first {
                        try await rest()
                        #expect(dock.terminals.count == 1 && dock.selected == terminal.id && terminal.state == .running(pid: nil))
                        card = .terminal
                        dock.terminals = []
                    } else {
                        continue
                    }
                    try await rest()
                    if !opened.contains(card) { opened.append(card) }
                }
            }
            return opened
        }
    }

    private static let sections = GitSection.allCases.map(InspectorCard.section)

    @Test("A name and a line are over the cards, and take no more than their own room")
    func heading() {
        #expect(InspectorEmptyState.title == "Details")
        #expect(InspectorEmptyState.intro == "Add views and tools beside this chat.")
        #expect(![InspectorEmptyState.title, InspectorEmptyState.intro].contains { $0.contains("\u{2014}") })

        func height(of view: some View) -> CGFloat { NSHostingView(rootView: view.fixedSize()).fittingSize.height }
        let state = InspectorEmptyState(hasFolder: true, isRepository: true, onOpen: { _ in }, onNewTerminal: {}, onChooseFolder: nil)
        let cards = BalancedCardGrid(items: InspectorCard.all(offersTerminal: true), minColumnWidth: 88, spacing: 8) { card in
            InspectorCardButton(card: card) {}
        }
        .frame(width: 304)
        let above = NSHostingView(rootView: state.frame(width: 360).fixedSize()).fittingSize.height - 32 - height(of: cards)
        #expect((45 ... 75).contains(above), "\(above)")
    }

    @Test("There is a card for each part of the project, and one for a terminal only where one can be opened")
    func cards() {
        #expect(InspectorCard.all(offersTerminal: false) == Self.sections)
        #expect(InspectorCard.all(offersTerminal: true) == Self.sections + [.terminal])
        #expect(InspectorCard.all(offersTerminal: true).map(\.title) == ["Changes", "Commits", "Worktrees", "Terminal"])
        for card in InspectorCard.all(offersTerminal: true) {
            #expect(NSImage(systemSymbolName: card.symbol, accessibilityDescription: nil) != nil)
        }
    }

    @Test("Every card waits for a folder, and those of the project for a repository in it, and it is said")
    func availability() {
        func open(hasFolder: Bool, isRepository: Bool) -> [InspectorCard] {
            InspectorCard.all(offersTerminal: true).filter { $0.isAvailable(hasFolder: hasFolder, isRepository: isRepository) }
        }
        #expect(open(hasFolder: true, isRepository: true) == Self.sections + [.terminal])
        #expect(open(hasFolder: true, isRepository: false) == [.terminal])
        #expect(open(hasFolder: false, isRepository: true).isEmpty)
        #expect(InspectorEmptyState.note(hasFolder: true, isRepository: true) == nil)
        #expect(InspectorEmptyState.note(hasFolder: true, isRepository: false)?.contains("Git repository") == true)
        #expect(InspectorEmptyState.note(hasFolder: false, isRepository: true)?.contains("folder") == true)
    }

    @Test("A press on a card opens its tab and shows it, and the cards are back once it is closed")
    func opens() async throws {
        let bench = Bench()
        defer { bench.window.close() }

        try await bench.load()
        #expect(try await bench.pressEverywhere() == Self.sections + [.terminal])
        #expect(bench.dock.foldersChosen == 0)
    }

    @Test("Without a folder no card does anything, and one can be chosen")
    func withoutFolder() async throws {
        let bench = Bench()
        defer { bench.window.close() }

        try await bench.rest()
        #expect(try await bench.pressEverywhere().isEmpty)
        #expect(bench.dock.foldersChosen > 0)
    }

    @Test("In a folder that is not a repository only a terminal can be opened")
    func withoutRepository() async throws {
        let bench = Bench(isRepository: false)
        defer { bench.window.close() }

        try await bench.load()
        #expect(bench.changes.isNotRepository)
        #expect(try await bench.pressEverywhere() == [.terminal])
        #expect(bench.dock.foldersChosen == 0)
    }

    @Test("The icons and the note can be read on every theme", arguments: CoCoTheme.allCases, [ColorScheme.light, .dark])
    func contrast(theme: CoCoTheme, scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let ground = Color(theme.groundColorName).resolve(in: environment)
        let lit    = Color.primary.resolve(in: environment).over(ground, opacity: 0.09)
        let icon   = Color(theme.accentColorName).legible(in: scheme, on: theme).resolve(in: environment)
        let note   = Color(ComposerBox.quietLabel).resolve(in: environment)
        // What WCAG asks of icons, and of small text.
        #expect(icon.over(lit).contrast(with: lit) >= 3)
        #expect(note.over(ground).contrast(with: ground) >= 4.5)
    }
}
#endif
