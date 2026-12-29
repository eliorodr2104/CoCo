#if os(macOS)
import SwiftUI
import Testing
@testable import CoCo

@Suite("Provider command line")
struct ProviderCommandLineTests {

    private typealias Kind = ProviderCommandLine.Token.Kind

    private func kinds(_ command: ProviderCommandLine) -> [[Kind]] {
        command.words.map { $0.map(\.kind) }
    }

    @Test("An executable alone is a name, or a folder and a name; none at all is an empty line")
    func alone() {
        #expect(kinds(ProviderCommandLine(executable: "claude")) == [[.executable]])
        let path = ProviderCommandLine(executable: "/opt/homebrew/bin/claude")
        #expect(path.words == [[.init(kind: .folder, text: "/opt/homebrew/bin/"), .init(kind: .executable, text: "claude")]])
        #expect(path.text == "/opt/homebrew/bin/claude")

        #expect(ProviderCommandLine(executable: "").groups.isEmpty)
        #expect(ProviderCommandLine(executable: "  ").text.isEmpty)
        #expect(ProviderCommandLine(executable: "/").text == "/")
    }

    @Test("Flags, their values and what is quoted are told apart")
    func arguments() {
        let command = ProviderCommandLine(
            executable: "codex", arguments: ["exec", "--model=gpt-5", "-c", "name=a b", "--verbose", "--", "-", "--note=it's"]
        )
        #expect(kinds(command) == [
            [.executable], [.value], [.flag, .mark, .value], [.flag], [.quoted], [.flag], [.value], [.value], [.flag, .mark, .quoted],
        ])
        #expect(command.text == #"codex exec --model=gpt-5 -c 'name=a b' --verbose -- - --note='it'\''s'"#)
    }

    @Test("A path with spaces is one part, in quotes")
    func spaces() {
        let command = ProviderCommandLine(executable: "/Applications/My Tools/agent", arguments: ["--root", "/Users/me/My Work", ""])
        #expect(kinds(command) == [[.executable], [.flag], [.quoted], [.quoted]])
        #expect(command.text == "'/Applications/My Tools/agent' --root '/Users/me/My Work' ''")
    }

    @Test("With no room for one line, the executable and each flag keep the values after them")
    func groups() {
        let command = ProviderCommandLine(executable: "npx", arguments: ["run", "-y", "pkg", "--port", "80", "81", "--fast"])
        #expect(command.groups.map { $0.map { $0.map(\.text).joined() } } == [["npx", "run"], ["-y", "pkg"], ["--port", "80", "81"], ["--fast"]])
        #expect(ProviderCommandLine(executable: "", arguments: ["80"]).text == "80")
    }

    @Test("What is shown is what is copied, with a colour for each kind")
    func shown() {
        let command = ProviderCommandLine(executable: "/bin/agent", arguments: ["acp", "--mode=a b"])
        let line    = ProviderCommandLine.highlighted(command.words, in: .dark, on: .graphite)
        #expect(String(line.characters) == command.text)
        // What is quiet is of one colour, a folder as well as a mark.
        #expect(Set(line.runs.compactMap(\.foregroundColor)).count == 5)
    }
}
#endif
