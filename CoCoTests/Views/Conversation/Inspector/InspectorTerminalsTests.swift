#if os(macOS)
import AppKit
import Foundation
import Observation
import SwiftUI
import Testing
@testable import CoCo

/// `Details` as a window has them, with terminals that have no shell.
@MainActor
struct InspectorTerminalsTests {

    @Observable
    final class Dock {

        var terminals: [StubTerminalSession]
        var selected : UUID?
        var closed   : [UUID] = []

        init(_ terminals: [StubTerminalSession]) { self.terminals = terminals }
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
                onChooseFolder    : nil,
                dockedTerminals   : dock.terminals,
                selectedTerminalID: $dock.selected,
                onNewTerminal     : {},
                onCloseTerminal   : { dock.closed.append($0) }
            )
        }
    }

    private let changes = GitChangesViewModel(service: GitWorkspaceService())
    private let dock    = Dock((0 ..< 3).map { _ in StubTerminalSession(scope: TerminalScope(threadID: UUID())) })

    private func window(width: CGFloat = 360) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // Without a size of its own, or the window would take that of the hosted view.
        let host = NSHostingView(rootView: Stage(changes: changes, dock: dock))
        host.sizingOptions = []
        window.contentView = host
        return window
    }

    private func lay(_ window: NSWindow) {
        window.contentView?.layoutSubtreeIfNeeded()
    }

    /// Long enough for whatever is going to happen by itself.
    private func rest(_ window: NSWindow) async throws {
        for _ in 0 ..< 30 {
            lay(window)
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private func terminals(in window: NSWindow) -> [TerminalHostContainerView] {
        func views(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
        return (window.contentView.map(views) ?? []).compactMap { $0 as? TerminalHostContainerView }
    }

    @Test("A shell starts once its tab is looked at, and those of the other tabs do not")
    func startsLazily() async throws {
        let window = window()
        defer { window.close() }

        changes.select(.changes)
        try await rest(window)
        #expect(dock.terminals.map(\.state) == [.idle, .idle, .idle])
        #expect(terminals(in: window).isEmpty)

        dock.selected = dock.terminals[1].id
        try await rest(window)
        #expect(dock.terminals.map(\.state) == [.idle, .running(pid: nil), .idle])
        #expect(terminals(in: window).map(\.session?.id) == [dock.terminals[1].id])

        dock.selected = dock.terminals[0].id
        try await rest(window)
        #expect(dock.terminals.map(\.state) == [.running(pid: nil), .running(pid: nil), .idle])
        #expect(terminals(in: window).map(\.session?.id) == [dock.terminals[0].id])
    }

    @Test("Without the terminal that was looked at, Details go back to the part of the project that was")
    func goesBack() async throws {
        let window = window()
        defer { window.close() }

        changes.select(.commits)
        dock.selected = dock.terminals[2].id
        try await rest(window)
        #expect(changes.section == .commits)

        // Another one going changes nothing.
        dock.terminals.removeFirst()
        try await rest(window)
        #expect(dock.selected == dock.terminals[1].id)

        dock.terminals.removeLast()
        try await rest(window)
        #expect(dock.selected == nil && changes.section == .commits)
        #expect(terminals(in: window).isEmpty)
        #expect(dock.terminals[0].state == .idle)
    }

    @Test("With no part of the project open the first terminal is shown, and nothing once the last one is gone")
    func empties() async throws {
        let window = window()
        defer { window.close() }

        try await rest(window)
        #expect(changes.section == nil && dock.selected == nil)
        #expect(terminals(in: window).map(\.session?.id) == [dock.terminals[0].id])

        dock.terminals.removeAll()
        try await rest(window)
        #expect(terminals(in: window).isEmpty)
    }

    @Test("A terminal chosen before it is docked is shown once it is")
    func waitsForItsTerminal() async throws {
        let window = window()
        defer { window.close() }

        changes.select(.changes)
        let late = StubTerminalSession(scope: TerminalScope(threadID: UUID()))
        dock.selected = late.id
        try await rest(window)
        #expect(dock.selected == late.id && terminals(in: window).isEmpty)

        dock.terminals.append(late)
        try await rest(window)
        #expect(terminals(in: window).map(\.session?.id) == [late.id])
        #expect(late.state == .running(pid: nil))
    }

    @Test("A column on its way to another width gives its terminal only the last one")
    func resizesOnce() async throws {
        let window = window()
        defer { window.close() }

        dock.selected = dock.terminals[0].id
        try await rest(window)
        let host  = try #require(terminals(in: window).first)
        let start = host.frame.width
        #expect(start > 300)

        var widths: Set<CGFloat> = []
        let watch = host.observe(\.frame, options: .new) { _, change in
            MainActor.assumeIsolated { _ = change.newValue.map { widths.insert($0.width) } }
        }
        defer { watch.invalidate() }
        for width in stride(from: CGFloat(360), through: 520, by: 8) {
            window.setContentSize(CGSize(width: width, height: 600))
            lay(window)
            await Task.yield()
        }
        try await rest(window)
        #expect(host.frame.width == start + 160)
        #expect(widths.subtracting([start]) == [start + 160])
    }

    @Test("A column that is closed starts nothing")
    func startsNothingOutOfSight() async throws {
        let window = window(width: 40)
        defer { window.close() }

        dock.selected = dock.terminals[0].id
        try await rest(window)
        #expect(dock.terminals[0].state == .idle && terminals(in: window).isEmpty)

        window.setContentSize(CGSize(width: 360, height: 600))
        try await rest(window)
        #expect(dock.terminals[0].state == .running(pid: nil))
    }
}
#endif
