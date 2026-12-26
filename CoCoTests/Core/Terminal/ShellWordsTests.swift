import Foundation
import Testing
@testable import CoCo

@Suite("Words on a command line")
struct ShellWordsTests {

    nonisolated private static let shells = ["/bin/sh", "/bin/zsh", "/bin/bash", "/bin/dash", "/bin/tcsh", "/opt/homebrew/bin/fish"]
        .filter { FileManager.default.isExecutableFile(atPath: $0) }

    nonisolated private static let hostile = [
        "/Applications/My Tools/codex", "it's", "a; touch pwned", "$(touch pwned)", "`touch pwned`", "a && b | c > d", "$HOME", "~/x",
        "*", "\"", "a\\", "\\'; touch pwned; '", "'\\''", "!!", "a!b", "#x", "=ls", "%1", "{a,b}", "FOO=bar", "'\u{301}; touch pwned; '\u{301}", "é 日本",
    ]

    @Test("Every shell reads back the word it was, and runs none of it", arguments: shells)
    func roundTrip(_ shell: String) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "coco-words-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        for word in Self.hostile {
            let process = Process()
            let output  = Pipe()
            process.executableURL       = URL(filePath: shell)
            process.arguments           = ["-c", "/usr/bin/printf %s \(try #require(ShellWords.quoted(word)))"]
            process.currentDirectoryURL = folder
            process.environment         = ["HOME": folder.path(percentEncoded: false), "PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8"]
            process.standardOutput      = output
            try process.run()
            let data = try output.fileHandleForReading.readToEnd() ?? Data()
            process.waitUntilExit()
            #expect(String(decoding: data, as: UTF8.self) == word)
        }
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "pwned").path(percentEncoded: false)))
    }

    @Test("A plain word stays as it is")
    func plain() {
        #expect(ShellWords.quoted("codex") == "codex")
        #expect(ShellWords.quoted("/opt/homebrew/bin/claude-1.2_x@y") == "/opt/homebrew/bin/claude-1.2_x@y")
    }

    @Test("What cannot be shown as it is, or would be an option, is no word", arguments: [
        "", "-a", "--help", "a\nb", "a\rb", "a\tb", "a\u{0}b", "a\u{1B}[201~b", "a\u{202E}b", "a\u{200B}b", "a\u{2028}b", "a\u{85}b",
    ])
    func refused(_ word: String) {
        #expect(ShellWords.quoted(word) == nil)
    }
}
