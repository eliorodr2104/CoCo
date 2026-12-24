#if os(macOS)
import AppKit
import Testing
@testable import CoCo

/// "Open" in the inspector, links and attachments all go through `SystemWorkspaceOpening`.
@MainActor
@Suite("Opening files")
struct WorkspaceOpeningTests {

    /// Notes what it is asked for, and opens nothing.
    private final class RecordingWorkspace: NSWorkspace {

        var opened  : [URL] = []
        var revealed: [URL] = []

        override func open(_ url: URL) -> Bool {
            opened.append(url)
            return true
        }

        override func activateFileViewerSelecting(_ fileURLs: [URL]) {
            revealed += fileURLs
        }

        override func urlForApplication(toOpen url: URL) -> URL? { nil }
    }

    @Test("What would run is shown in the Finder, also behind a symbolic link; the rest opens")
    func opensOnlyDocuments() throws {
        let files  = FileManager.default
        let folder = URL.temporaryDirectory.appending(path: "CoCoTests-\(UUID().uuidString)")
        defer { try? files.removeItem(at: folder) }
        try files.createDirectory(at: folder.appending(path: "Tool.app"), withIntermediateDirectories: true)

        func file(_ name: String, permissions: Int = 0o644) throws -> URL {
            let url = folder.appending(path: name)
            try #require(files.createFile(atPath: url.path, contents: Data(), attributes: [.posixPermissions: permissions]))
            return url
        }
        func link(_ name: String, to target: String) throws -> URL {
            let url = folder.appending(path: name)
            try files.createSymbolicLink(atPath: url.path, withDestinationPath: target)
            return url
        }

        let running = [
            folder.appending(path: "Tool.app"),
            try file("setup.command"),
            try file("build", permissions: 0o755),
            try link("notes.txt", to: "setup.command"),
            try link("app.md", to: "Tool.app"),
            try link("build.txt", to: "build"),
            try link("twice.txt", to: "notes.txt"),
        ]
        let document = try file("Foo.swift")
        let address  = try #require(URL(string: "https://example.com/setup.command"))
        let safe     = [document, try link("Bar.swift", to: "Foo.swift"), folder, address]

        let recorder = RecordingWorkspace()
        let opening  = SystemWorkspaceOpening(workspace: recorder)
        for url in running {
            #expect(!opening.open(url))
            #expect(!opening.open(url, line: 3))
        }
        #expect(recorder.opened.isEmpty)
        #expect(recorder.revealed == running.flatMap { [$0, $0] })

        recorder.revealed = []
        for url in safe { #expect(opening.open(url)) }
        #expect(opening.open(document, line: 3))
        #expect(recorder.opened == safe + [document])
        #expect(recorder.revealed.isEmpty)
    }

    @Test("A file's address is no link to open", arguments: [
        "file:/bin/ls", "file:///bin/ls", "file://localhost/bin/ls", "FILE:/bin/ls", "File://localhost/Applications/Tool.app", "/bin/ls",
    ])
    func rejectsFiles(link: String) {
        #expect(RowAction.openableURL(link) == nil)
    }

    @Test("Web and mail addresses still open", arguments: ["https://example.com", "HTTP://example.com", "mailto:a@example.com"])
    func opensAddresses(link: String) {
        #expect(RowAction.openableURL(link)?.absoluteString == link)
    }
}
#endif
