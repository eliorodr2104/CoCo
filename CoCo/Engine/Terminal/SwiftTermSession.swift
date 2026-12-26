#if os(macOS)
import AppKit
import Observation
import SwiftTerm
import SwiftUI

/// A terminal whose shell and view are SwiftTerm's.
///
/// The shell belongs to the view, and the view to this session. Hosts only borrow it, so moving it between windows, or
/// having it in none, changes nothing for the shell. Out of a window it draws nothing and still takes in the output.
@Observable
final class SwiftTermSession: TerminalSessionProtocol {

    private static let titleLimit = 200
    private static let tick       : Duration = .milliseconds(20)
    /// How many ticks a shell that reads its line has to say it takes pastes.
    private static let pasteTicks = 10
    /// How many ticks a shell has to take its line over, before it is typed ahead for as a person would.
    private static let readyTicks = 150

    nonisolated let id = UUID()
    nonisolated let scope: TerminalScope

    private(set) var title     : String
    private(set) var cwd       : URL
    private(set) var state     = TerminalSessionState.idle
    private(set) var exitedAt  : Date?
    private(set) var isAttached = false
    /// Set by `terminate()`, for good.
    private var isClosed       = false

    var isInteractive: Bool {
        if case .running = state { !isClosed } else { false }
    }

    @ObservationIgnored private let options      : TerminalLaunchOptions
    @ObservationIgnored private let resolver     : any LoginShellResolving
    @ObservationIgnored private let grace        : Duration
    @ObservationIgnored private let hasFixedTitle: Bool
    @ObservationIgnored private let process      = ShellProcess()

    @ObservationIgnored private var view         : LocalProcessTerminalView?
    @ObservationIgnored private var bridge       : SwiftTermBridge?
    @ObservationIgnored private var palette      : TerminalThemePalette?
    /// Commands from before the shell could read any.
    @ObservationIgnored private var waiting      : [(command: String, execute: Bool)] = []
    @ObservationIgnored private var typing       : Task<Void, Never>?
    @ObservationIgnored private var isReady      = false
    /// The one run of the kill sequence, which every caller waits for.
    @ObservationIgnored private var ending       : Task<Void, Never>?

    init(
        scope   : TerminalScope,
        options : TerminalLaunchOptions,
        title   : String?,
        resolver: any LoginShellResolving,
        grace   : Duration
    ) {
        self.scope         = scope
        self.options       = options
        self.resolver      = resolver
        self.grace         = grace
        self.title         = title ?? "Terminal"
        self.hasFixedTitle = title != nil
        self.cwd           = options.cwd
    }

    isolated deinit {
        typing?.cancel()
        process.abandon()
    }

    // MARK: Shell

    func startIfNeeded() {
        guard state == .idle, !isClosed else { return }

        // `forkpty` would start it in the app's own folder instead, and run the command there.
        let folder = options.cwd.path(percentEncoded: false)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue else {
            fail("The folder \(folder) isn't there.")
            return
        }

        let shell = resolver.resolve(override: options.shellOverride)
        let view  = makeViewIfNeeded()
        ShellProcess.keepDescriptorsFromChildren()
        view.startProcess(
            executable      : shell.path,
            environment     : TerminalEnvironment.variables(for: shell, overrides: options.environmentOverrides)
                .map { "\($0.key)=\($0.value)" },
            execName        : shell.execName,
            currentDirectory: folder
        )
        let pid = view.process.shellPid
        guard pid > 0 else {
            fail("Couldn't open a terminal for \(shell.name).")
            return
        }
        process.adopt(pid)
        state = .running(pid: pid)
        if !hasFixedTitle {
            title = shell.name
        }
        if let command = options.initialCommand {
            sendCommand(command, execute: true)
        }
    }

    func sendCommand(
        _ command: String,
        execute  : Bool
    ) {
        startIfNeeded()
        guard isInteractive else { return }

        waiting.append((command, execute))
        if isReady {
            typeWaiting()
        } else if typing == nil {
            typing = Task { [weak self] in
                var ticks = (all: 0, reading: 0)
                while !Task.isCancelled, self?.typeIfReady(&ticks) == false {
                    try? await Task.sleep(for: Self.tick)
                }
            }
        }
    }

    func sendInterrupt() {
        guard isInteractive else { return }

        view?.send(TerminalKeystrokes.interrupt)
    }

    /// Types what waits if the shell can read it, and says whether there is nothing more to wait for.
    ///
    /// Typed any earlier, it shows twice, a line over 1024 bytes is cut, and a question asked while the shell starts, a
    /// password perhaps, is answered with it. A shell that edits its line takes over from the terminal's own editing
    /// first, which shows on this side. One that never does is typed ahead for, unless what is typed is kept hidden.
    private func typeIfReady(_ ticks: inout (all: Int, reading: Int)) -> Bool {
        guard isInteractive, let view else { return true }

        var modes = termios()
        guard tcgetattr(view.process.childfd, &modes) == 0 else { return false }

        ticks.all += 1
        if modes.c_lflag & tcflag_t(ICANON) == 0 {
            ticks.reading += 1
            guard view.terminal.bracketedPasteMode || ticks.reading > Self.pasteTicks else { return false }
        } else {
            ticks.reading = 0
            guard ticks.all > Self.readyTicks, modes.c_lflag & tcflag_t(ECHO) != 0 else { return false }
        }
        isReady = true
        typing  = nil
        typeWaiting()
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

    // MARK: End

    func terminate() async {
        isClosed = true
        waiting  = []
        typing?.cancel()
        detachHostView()

        await endProcesses().value
        finish(process.status ?? SIGKILL)

        // The view has the scrollback and the terminal's own end of the pseudo-terminal, and both go with it.
        // `LocalProcess.terminate()` is of no use: it signals the shell by a number that is free again by now.
        view?.terminalDelegate = nil
        view?.processDelegate  = nil
        view   = nil
        bridge = nil
        // A shell whose last output nobody read can only leave once that end is closed.
        await process.end(grace: .zero)
    }

    private func endProcesses() -> Task<Void, Never> {
        if let ending { return ending }

        let task = Task { [process, grace] in await process.end(grace: grace) }
        ending = task
        return task
    }

    private func finish(_ status: Int32) {
        guard case .running = state else { return }

        state    = TerminalSessionState(waitStatus: status)
        exitedAt = .now
    }

    private func fail(_ reason: String) {
        state    = .failed(reason)
        exitedAt = .now
    }

    // MARK: What the bridge hears

    /// The shell is gone, by itself or not. What it left running in the background goes too: with its terminal closed
    /// there is no way back to it.
    func shellEnded(reported: Int32?) {
        if let status = process.collect(reported: reported) {
            finish(status)
        } else {
            // Told a moment before the exit can be collected.
            Task { [weak self, process] in
                while process.collect() == nil, self != nil {
                    try? await Task.sleep(for: .milliseconds(5))
                }
                if let status = process.status {
                    self?.finish(status)
                }
            }
        }
        _ = endProcesses()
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
