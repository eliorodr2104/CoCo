import Testing
@testable import CoCo

struct GitFilePatchTests {

    @Test("Splits a patch by file, under the name each has now, and leaves out those with no lines")
    func files() throws {
        let patch = [
            "diff --git a/old.txt b/new.txt", "similarity index 90%", "rename from old.txt", "rename to new.txt",
            "--- a/old.txt", "+++ b/new.txt", "@@ -10,3 +12,3 @@ func here()", " same\r", "--- not a header", "+++ nor this",
            "@@ -40 +42 @@", "-x", "\\ No newline at end of file", "+y",
            "diff --git a/gone file.txt b/gone file.txt", "deleted file mode 100644",
            "--- a/gone file.txt\t", "+++ /dev/null", "@@ -1 +0,0 @@", "-bye",
            #"diff --git "a/q\"\303\251.txt" "b/q\"\303\251.txt""#, #"--- "a/q\"\303\251.txt""#, #"+++ "b/q\"\303\251.txt""#, "@@ -0,0 +1 @@", "+hi",
            "diff --git a/p.png b/p.png", "Binary files a/p.png and b/p.png differ", "",
        ].joined(separator: "\n")

        let files = GitFilePatch.files(in: patch)
        #expect(Set(files.keys) == ["new.txt", "gone file.txt", "q\"é.txt"])
        let lines = try #require(files["new.txt"]).lines
        #expect(lines.map(\.kind) == [.hunk, .context, .deletion, .addition, .hunk, .deletion, .addition])
        #expect(lines.map(\.number) == [nil, 12, 11, 13, nil, 40, 42])
        #expect(lines[0].text == "func here()" && lines[2].text == "-- not a header")
        #expect(files["gone file.txt"]?.lines.map(\.kind) == [.hunk, .deletion])
        #expect(GitFilePatch.files(in: "").isEmpty)
    }

    @Test("A new file has as many lines as it may, a count of the others, and changes with them")
    func newFile() {
        func made(_ text: String) -> [Int] {
            let patch = GitFilePatch(newFile: text, limit: 2)
            return [patch.lines.count, patch.leftOver]
        }
        #expect(made("") == [0, 0])
        #expect(made("a") == [1, 0])
        #expect(made("a\nb") == [2, 0])
        #expect(made("a\nb\n") == [2, 0])
        #expect(made("a\nb\nc") == [2, 1])
        #expect(made("a\nb\nc\n\n") == [2, 2])
        #expect(GitFilePatch(newFile: "a\n\nb\n").lines.map(\.text) == ["a", "", "b"])

        let prints = ["a\nb\nc", "a\nb\nd", "a\nb\nc"].map { GitFilePatch(newFile: $0, limit: 2).fingerprints }
        #expect(prints[0] == prints[2] && prints[0] != prints[1])
    }
}
