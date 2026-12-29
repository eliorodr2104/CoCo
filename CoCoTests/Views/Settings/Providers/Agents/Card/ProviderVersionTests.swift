#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// Made up installations in a folder of their own, laid out as each installer does.
@Suite("Provider version")
final class ProviderVersionTests {

    private let folder = FileManager.default.temporaryDirectory.appending(path: "coco-version-\(UUID().uuidString)")

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @discardableResult
    private func install(_ path: String, saying text: String = "") -> URL {
        let file = folder.appending(path: path)
        #expect(throws: Never.self) {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        return file
    }

    private func version(linkedTo file: URL) -> String? {
        let link = folder.appending(path: "bin-\(UUID().uuidString)")
        #expect(throws: Never.self) {
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        }
        return ProviderVersion.installed(at: link.path(percentEncoded: false))
    }

    @Test("Homebrew and Claude's installer tell it in the path", arguments: [
        ("Cellar/opencode/2.5.1/bin/opencode", "2.5.1"),
        ("Cellar/kimi-code/2.11.0_1/bin/kimi", "2.11.0"),
        ("Caskroom/antigravity-cli/1.5.30,6546581994995712/wrappers/agy", "1.5.30"),
        ("share/claude/versions/2.1.353", "2.1.353"),
    ])
    func path(place: String, expected: String) {
        #expect(version(linkedTo: install(place)) == expected)
    }

    @Test("npm tells it in the package, scoped or not, and Node's own is not taken for it")
    func npm() {
        let scoped = install("node/v20.1.0/lib/node_modules/@openai/codex/bin/codex.js")
        #expect(version(linkedTo: scoped) == nil)
        install("node/v20.1.0/lib/node_modules/@openai/codex/package.json", saying: #"{"name":"codex","version":"0.179.0"}"#)
        #expect(version(linkedTo: scoped) == "0.179.0")

        let plain = install("lib/node_modules/opencode-ai/bin/opencode")
        install("lib/node_modules/opencode-ai/package.json", saying: #"{"version":"1.2.3-beta.1"}"#)
        #expect(version(linkedTo: plain) == "1.2.3-beta.1")
    }

    @Test("A place that does not tell is not guessed from", arguments: ["pyenv/versions/3.12.1/bin/vibe-acp", "bin/kimi"])
    func unknown(place: String) {
        #expect(version(linkedTo: install(place)) == nil)
    }
}
#endif
