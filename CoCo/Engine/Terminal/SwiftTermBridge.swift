#if os(macOS)
import AppKit
import os
import SwiftTerm

/// Stands between SwiftTerm's view and its session.
///
/// `LocalProcessTerminalView` is its own delegate: it writes to a process of its own, which is not the one here, and lets
/// any program read and write the pasteboard (OSC 52), over `ssh` too. Those methods cannot be overridden, so this takes
/// the delegate's place. The protocol's default refuses the reading.
final class SwiftTermBridge: TerminalViewDelegate {

    nonisolated private static let log = Logger(subsystem: "app.coco", category: "Terminal")

    nonisolated private static let webSchemes: Set = ["http", "https", "mailto"]

    private weak var session: SwiftTermSession?

    init(
        session: SwiftTermSession,
        view   : LocalProcessTerminalView
    ) {
        self.session = session
        view.terminalDelegate = self
    }

    // MARK: The session's

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        session?.viewResized()
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        session?.write(data)
    }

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

    // MARK: Nobody's

    /// What a program writes there would be pasted somewhere else later, unseen. The person's own ⌘C does not come here.
    func clipboardCopy(source: TerminalView, content: Data) {
        Self.log.notice("A terminal's program was kept from writing \(content.count) bytes to the pasteboard")
    }

    func scrolled(source: TerminalView, position: Double) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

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
