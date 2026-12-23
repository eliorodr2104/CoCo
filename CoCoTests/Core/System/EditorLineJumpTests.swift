#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@Suite("Editor line jump")
struct EditorLineJumpTests {

    private let app = URL(filePath: "/Applications/Editor.app")

    private func jump(
        _ path  : String,
        line    : Int = 42,
        bundleID: String?
    ) -> EditorLineJump? {
        EditorLineJump(file: URL(filePath: path), line: line, app: app, bundleID: bundleID)
    }

    @Test("Each editor's own tool is given the line its way", arguments: [
        ("com.apple.dt.Xcode", "Contents/Developer/usr/bin/xed", ["--line", "42", "/a/Foo.swift"]),
        ("com.microsoft.VSCode", "Contents/Resources/app/bin/code", ["--goto", "/a/Foo.swift:42"]),
        ("com.todesktop.230313mzl4w4u92", "Contents/Resources/app/bin/cursor", ["--goto", "/a/Foo.swift:42"]),
        ("dev.zed.Zed", "Contents/MacOS/cli", ["/a/Foo.swift:42"]),
    ])
    func arguments(bundleID: String, tool: String, arguments: [String]) throws {
        let jump = try #require(jump("/a/Foo.swift", bundleID: bundleID))
        #expect(jump.executable.path == "/Applications/Editor.app/" + tool)
        #expect(jump.arguments == arguments)
    }

    @Test("Another app, or a line that cannot be, opens the file plainly")
    func fallsBack() {
        #expect(jump("/a/Foo.swift", bundleID: "com.apple.TextEdit") == nil)
        #expect(jump("/a/Foo.swift", bundleID: nil) == nil)
        #expect(jump("/a/Foo.swift", line: 0, bundleID: "com.apple.dt.Xcode") == nil)
    }

    @Test("A path an agent wrote stays one argument, whatever is in it")
    func pathsAreNoCommands() throws {
        let link = "/a b/$(touch x); --wait `id`/Foo.swift:7"
        let file = try #require(FileReference(link))
        let url  = try #require(file.url(in: nil))
        let jump = try #require(jump(url.path, line: file.line ?? 0, bundleID: "com.apple.dt.Xcode"))
        #expect(jump.arguments == ["--line", "7", "/a b/$(touch x); --wait `id`/Foo.swift"])
    }

    @Test("A tool that is not there does not start; one that fails later falls back")
    func reportsFailure() async throws {
        #expect(try #require(jump("/a/Foo.swift", bundleID: "dev.zed.Zed")).run {} == false)

        // An editor whose tool always fails.
        let folder = URL.temporaryDirectory.appending(path: "CoCoTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let tools = folder.appending(path: "Contents/MacOS")
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: tools.appending(path: "cli"), withDestinationURL: URL(filePath: "/usr/bin/false"))
        let failing = try #require(EditorLineJump(file: URL(filePath: "/a/Foo.swift"), line: 1, app: folder, bundleID: "dev.zed.Zed"))
        await withCheckedContinuation { continuation in
            #expect(failing.run { continuation.resume() })
        }
    }
}
#endif
