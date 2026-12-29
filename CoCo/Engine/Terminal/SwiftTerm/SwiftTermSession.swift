#if os(macOS)
import AppKit
import Observation
import SwiftTerm
import SwiftUI

/// A terminal drawn by SwiftTerm, with a shell of this app's own.
///
/// SwiftTerm can start a shell too, and is not asked to: it starts it in another folder when it cannot go to the one it
/// was given, hands it the app's open files, and collects it at once, when its number is still needed to end the rest.
///
/// The shell and the view belong to this session. Hosts only borrow the view, so moving it between windows, or having it
/// in none, changes nothing for the shell. Out of a window it draws nothing and still takes in the output.
@Observable
final class SwiftTermSession: TerminalSessionProtocol {

    private static let titleLimit = 200
    /// How much output is taken in at once, before the main thread may do something else.
    private static let mouthful   = 64 * 1024

    nonisolated let id = UUID()
    nonisolated let scope: TerminalScope

    private(set) var title     : String
    private(set) var cwd       : URL
    private(set) var state     = TerminalSessionState.idle
    private(set) var exitedAt  : Date?
    private(set) var isAttached = false
    private(set) var isStuck    = false
    /// Set by `terminate()`, for good.
    private var isClosed       = false

    var isInteractive: Bool {
        if case .running = state { !isClosed } else { false }
    }

    @ObservationIgnored private let options      : TerminalLaunchOptions
    @ObservationIgnored private let resolver     : any LoginShellResolving
    @ObservationIgnored private let grace        : Duration
    @ObservationIgnored private let hasFixedTitle: Bool
    @ObservationIgnored private let process      : ShellProcess

    @ObservationIgnored private var launching    : Task<Void, Never>?
    @ObservationIgnored private var terminal     : PseudoTerminal?
    @ObservationIgnored private var shellName    = ""

    @ObservationIgnored private var view         : LocalProcessTerminalView?
    @ObservationIgnored private var bridge       : SwiftTermBridge?
    @ObservationIgnored private var palette      : TerminalThemePalette?
    /// Commands from before the shell could read any.
    @ObservationIgnored private var waiting      : [(command: String, execute: Bool)] = []
    @ObservationIgnored private var typing       : Task<Void, Never>?
    @ObservationIgnored private var isReady      = false
    /// The one run of the kill sequence, which every caller waits for.
    @ObservationIgnored private var ending       : Task<Bool, Never>?

    init(
        scope   : TerminalScope,
        options : TerminalLaunchOptions,
        title   : String?,
        resolver: any LoginShellResolving,
        grace   : Duration,
        process : ShellProcess = ShellProcess()
    ) {
        self.scope         = scope
        self.options       = options
        self.resolver      = resolver
        self.grace         = grace
        self.process       = process
        self.title         = title ?? "Terminal"
        self.hasFixedTitle = title != nil
        self.cwd           = options.cwd
    }

    isolated deinit {
        typing?.cancel()
        terminal?.close()
        process.abandon()
    }

    // MARK: Shell

    func startIfNeeded() {
        guard state == .idle, !isClosed, launching == nil else { return }

        if let command = options.initialCommand {
            waiting.append((command, true))
        }
        let size   = makeViewIfNeeded().getWindowSize()
        let onExit = { @Sendable [weak self] in
            _ = Task { @MainActor [weak self] in self?.shellEnded() }
        }
        launching = Task { [weak self, options, resolver, process] in
            do throws(ShellLaunchFailure) {
                let shell = try await ShellLauncher.launch(options, resolver: resolver, size: size, process: process, onExit: onExit)
                if let shell { self?.launched(shell) }
            } catch {
                self?.fail(error.reason)
            }
        }
    }

    private func launched(_ shell: ShellLauncher.Shell) {
        // Already being ended, and its terminal goes with it.
        guard !isClosed, let view else { return }

        terminal  = shell.terminal
        shellName = shell.login.name
        state     = .running(pid: shell.pid)
        if !hasFixedTitle {
            title = shellName
        }
        // It may have changed since.
        viewResized()
        take(from: shell.terminal, to: view)
        typeWhenReady()
    }

    private func take(
        from terminal: PseudoTerminal,
        to view      : LocalProcessTerminalView
    ) {
        Task { [weak view] in
            while let bytes = await terminal.output() {
                for start in stride(from: 0, to: bytes.count, by: Self.mouthful) {
                    view?.feed(byteArray: bytes[start ..< min(start + Self.mouthful, bytes.count)])
                    await Task.yield()
                }
            }
            terminal.close()
        }
    }

    func sendCommand(
        _ command: String,
        execute  : Bool
    ) {
        startIfNeeded()
        guard !isClosed, !hasExited else { return }

        waiting.append((command, execute))
        if isReady {
            typeWaiting()
        } else {
            typeWhenReady()
        }
    }

    func sendInterrupt() {
        forgetWaiting()
        guard isInteractive else { return }

        view?.send(TerminalKeystrokes.interrupt)
    }

    /// Types what waits once the shell reads its line, unless it waits already or is not up yet.
    private func typeWhenReady() {
        guard typing == nil, !waiting.isEmpty, isInteractive else { return }

        typing = Task { [weak self, shellName] in
            var readiness = ShellReadiness(shell: shellName)
            while !Task.isCancelled, self?.typeIfReady(&readiness) == false {
                try? await Task.sleep(for: ShellReadiness.tick)
            }
        }
    }

    /// Says whether there is nothing more to wait for.
    private func typeIfReady(_ readiness: inout ShellReadiness) -> Bool {
        guard isInteractive, let view, let modes = terminal?.modes() else { return true }

        switch readiness.check(modes, takesPastes: view.terminal.bracketedPasteMode) {
        case .wait:
            return false
        case .ready:
            isReady = true
            typing  = nil
            typeWaiting()
        case .hopeless:
            forgetWaiting()
            view.feed(text: "\r\n[CoCo: \(shellName) is waiting for something else, so the command was not run.]\r\n")
        }
        return true
    }

    private func typeWaiting() {
        guard let view else { return }

        for (command, execute) in waiting {
            view.send(txt: TerminalKeystrokes.typing(
                command, execute: execute, isBracketed: view.terminal.bracketedPasteMode
            ))
        }
        waiting = []
    }

    private func forgetWaiting() {
        waiting = []
        typing?.cancel()
        typing  = nil
    }

    // MARK: End

    func terminate() async {
        isClosed = true
        forgetWaiting()
        detachHostView()

        _ = await endProcesses().value

        // The view has the scrollback, which goes with it. A shell whose last output nobody read can only leave once this
        // end is closed.
        terminal?.close()
        view?.terminalDelegate = nil
        view     = nil
        bridge   = nil
        isStuck  = await !process.end(grace: .zero)
        finish()
    }

    private func endProcesses() -> Task<Bool, Never> {
        if let ending { return ending }

        let task = Task { [process, grace] in await process.end(grace: grace) }
        ending = task
        return task
    }

    /// Only with what the system said of the shell: a shell that would not end did not exit.
    private func finish() {
        guard case .running = state else { return }

        forgetWaiting()
        if let status = process.status {
            state    = TerminalSessionState(waitStatus: status)
            exitedAt = .now
        } else {
            fail("\(shellName) did not end when it was told to.")
        }
    }

    private func fail(_ reason: String) {
        guard !hasExited else { return }

        waiting  = []
        state    = .failed(reason)
        exitedAt = .now
    }

    /// The shell is gone, by itself or not. What it left running in the background goes too: with its terminal closed
    /// there is no way back to it.
    private func shellEnded() {
        _ = endProcesses()
        Task { [weak self, process] in
            _ = await process.finalStatus()
            self?.finish()
        }
    }

    // MARK: What the bridge hears

    /// What the person types, and what the terminal answers a program that asks it something.
    func write(_ bytes: ArraySlice<UInt8>) {
        if isInteractive {
            terminal?.write(bytes)
        }
    }

    func viewResized() {
        if let view {
            terminal?.resize(to: view.getWindowSize())
        }
    }

    func shellNamedItself(_ name: String) {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.titleLimit))
        guard !hasFixedTitle, !name.isEmpty, name != title else { return }

        title = name
    }

    func shellMoved(to directory: URL) {
        if directory != cwd {
            cwd = directory
        }
    }

    // MARK: View

    func attachHostView() -> NSView {
        let view = makeViewIfNeeded()
        isAttached = true
        return view
    }

    func detachHostView() {
        view?.removeFromSuperview()
        isAttached = false
    }

    func applyTheme(
        _ theme   : CoCoTheme,
        appearance: ColorScheme
    ) {
        let palette = TerminalThemeMapper.palette(for: theme, appearance: appearance)
        guard palette != self.palette else { return }

        self.palette = palette
        if let view {
            Self.paint(view, with: palette)
        }
    }

    private func makeViewIfNeeded() -> LocalProcessTerminalView {
        if let view { return view }

        // Without a frame the size is that of the options, until a host gives it one.
        let view = LocalProcessTerminalView(
            frame  : .zero,
            font   : TerminalFontResolver.installed,
            options: TerminalOptions(cols: 80, rows: 24, scrollback: max(0, options.scrollbackLines))
        )
        bridge    = SwiftTermBridge(session: self, view: view)
        self.view = view
        if let palette {
            Self.paint(view, with: palette)
        }
        return view
    }

    private static func paint(
        _ view      : LocalProcessTerminalView,
        with palette: TerminalThemePalette
    ) {
        func color(_ color: SwiftUI.Color.Resolved) -> NSColor {
            NSColor(srgbRed: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: 1)
        }
        view.nativeForegroundColor       = color(palette.foreground)
        view.nativeBackgroundColor       = color(palette.background)
        view.caretColor                  = color(palette.cursor)
        view.caretTextColor              = color(palette.cursorText)
        view.selectedTextBackgroundColor = color(palette.selection)
        view.selectedTextForegroundColor = color(palette.selectionText)
        // Last: it repaints with all of them.
        view.installColors(palette.ansi.map {
            SwiftTerm.Color(red8: UInt16($0.red * 255 + 0.5), green8: UInt16($0.green * 255 + 0.5), blue8: UInt16($0.blue * 255 + 0.5))
        })
    }
}
#endif
