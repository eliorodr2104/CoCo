#if os(macOS)
import AppKit
import SwiftTerm

/// Stands between SwiftTerm's view and its session.
///
/// `LocalProcessTerminalView` is its own delegate, and answers any program that asks for the pasteboard (OSC 52), over
/// `ssh` too. That method cannot be overridden, so this takes the delegate's place, hands the view what is its own, and
/// leaves that request to the protocol's default, which refuses it.
final class SwiftTermBridge: TerminalViewDelegate, LocalProcessTerminalViewDelegate {

    nonisolated private static let webSchemes: Set = ["http", "https", "mailto"]

    private weak var session: SwiftTermSession?
    private weak var view   : LocalProcessTerminalView?

    init(
        session: SwiftTermSession,
        view   : LocalProcessTerminalView
    ) {
        self.session = session
        self.view    = view
        view.terminalDelegate = self
        view.processDelegate  = self
    }

    // MARK: The view's own

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        view?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        view?.send(source: source, data: data)
    }

    func clipboardCopy(source: TerminalView, content: Data) {
        view?.clipboardCopy(source: source, content: content)
    }

    func scrolled(source: TerminalView, position: Double) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    // MARK: The session's

    func setTerminalTitle(source: TerminalView, title: String) {
        session?.shellNamedItself(title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        if let directory = directory.flatMap(Self.localDirectory) {
            session?.shellMoved(to: directory)
        }
    }

    /// Only opens the web. Anything a program writes can look like a link, and opening a file can run it.
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        if let url = Self.webURL(link) {
            NSWorkspace.shared.open(url)
        }
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        session?.shellEnded(reported: exitCode)
    }

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

    // MARK: Reading

    nonisolated static func webURL(_ link: String) -> URL? {
        guard let url = URL(string: link), let scheme = url.scheme?.lowercased(), webSchemes.contains(scheme) else {
            return nil
        }
        return url
    }

    /// The folder in an OSC 7 report, which is a `file:` URL with the name of the machine: over `ssh`, another one.
    nonisolated static func localDirectory(_ report: String) -> URL? {
        guard let url = URL(string: report), url.isFileURL else { return nil }

        let host = url.host(percentEncoded: false) ?? ""
        guard host.isEmpty || host == "localhost" || host == machineName() else { return nil }

        return URL(filePath: url.path(percentEncoded: false), directoryHint: .isDirectory)
    }

    /// `ProcessInfo.hostName` may ask the network.
    nonisolated static func machineName() -> String {
        var name = [CChar](repeating: 0, count: Int(MAXHOSTNAMELEN) + 1)
        guard gethostname(&name, name.count - 1) == 0 else { return "" }

        return String(decoding: name.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
    }
}
#endif
