#if os(macOS)
import Foundation

/// A file an agent links to: its path as written and the line it means, if any.
///
/// Agents write the same place as `file:///a/Foo.swift#L42`, `/a/Foo.swift:42` or `Views/Foo.swift:42:7`.
/// Anything that could be a web address is no file.
nonisolated struct FileReference: Sendable, Hashable {

    let path  : String
    let line  : Int?
    let column: Int?

    init(path: String, line: Int) {
        self.path = path
        self.line = line
        column    = nil
    }

    init?(_ destination: String) {
        var text   = destination
        var isFile = false
        if text.lowercased().hasPrefix("file://") {
            text   = String(text.dropFirst("file://".count))
            isFile = text.hasPrefix("/")
            guard isFile else { return nil }
        }
        guard !text.contains("://"), !text.hasPrefix("//") else { return nil }

        var line  : Int?
        var column: Int?
        if let hash = text.firstIndex(of: "#") {
            if let match = text[hash...].wholeMatch(of: /#L(\d+)(?:C(\d+))?(?:-.*)?/) {
                line   = Int(match.1)
                column = match.2.flatMap { Int($0) }
            }
            text = String(text[..<hash])
        }
        if line == nil, let match = text.firstMatch(of: /:(\d+)(?::(\d+))?(?:-\d+)?$/) {
            line   = Int(match.1)
            column = match.2.flatMap { Int($0) }
            text.removeSubrange(match.range)
        }
        text = text.removingPercentEncoding ?? text
        guard !text.isEmpty else { return nil }

        if !isFile, !["/", "~/", "./", "../"].contains(where: text.hasPrefix) {
            guard !text.contains(where: { ":?@\n".contains($0) }),
                  FileExtensionIcon.isKnown((text as NSString).pathExtension) || line != nil && text.contains("/")
            else { return nil }
        }
        path        = text
        self.line   = line
        self.column = column
    }

    var name: String {
        let last = (path as NSString).lastPathComponent
        return last.isEmpty ? path : last
    }

    /// The line and the column, as in `:42:7`.
    var place: String? {
        line.map { line in ":\(line)" + (column.map { ":\($0)" } ?? "") }
    }

    var fileExtension: String {
        let written = (path as NSString).pathExtension.lowercased()
        return written.isEmpty ? "txt" : written
    }

    /// What to call the file when the link says `text`: its name, unless the text is words of the agent's own.
    func label(for text: String) -> String {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != name, FileReference(text)?.name != name else { return name }

        return text
    }

    /// Where the file is, a relative path being in `folder`; nil for one of no known folder.
    func url(in folder: URL?) -> URL? {
        if path.hasPrefix("/") { return URL(filePath: path) }
        if path.hasPrefix("~/") { return URL(filePath: (path as NSString).expandingTildeInPath) }

        return folder.map { $0.appending(path: path).standardizedFileURL }
    }

    /// Whether opening the file at `url`, or what it is a symbolic link to, could run it, so it is shown in the
    /// Finder instead: an agent wrote the link.
    static func runs(_ url: URL) -> Bool {
        let runnable: Set = ["app", "command", "tool", "terminal", "workflow", "scpt", "applescript", "pkg", "mpkg", "jar", "action", "shortcut"]
        let target   = url.resolvingSymlinksInPath()
        guard ![url, target].contains(where: { runnable.contains($0.pathExtension.lowercased()) }) else { return true }

        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: target.path, isDirectory: &isFolder)
            && !isFolder.boolValue
            && FileManager.default.isExecutableFile(atPath: target.path)
    }
}
#endif
