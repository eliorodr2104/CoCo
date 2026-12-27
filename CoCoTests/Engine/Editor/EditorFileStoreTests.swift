import CryptoKit
import Foundation
import Synchronization
import Testing
@testable import CoCo

@Suite("Editor file store")
struct EditorFileStoreTests {

    // MARK: Where files may be

    @Test("A file is found by any name of it, with spaces, percent signs and accents, and by a path that turns back")
    func findsFiles() async throws {
        let project = try ProjectFolder([
            "Sources/My File.swift": "a\n",
            "Sources/100%25 real.swift": "b\n",
            "Sources/Übersicht é.md": "c\n",
        ])
        let store = EditorFileStore()

        for (name, text) in [("My File.swift", "a\n"), ("100%25 real.swift", "b\n"), ("Übersicht é.md", "c\n")] {
            let file = try await store.locate(project.url("Sources/\(name)"), in: project.root)
            #expect(file.relativePath == "Sources/\(name)")
            #expect(try await store.read(file).text == text)
        }

        // As it is written in a link.
        let encoded = try #require(URL(string: project.url("Sources/My File.swift").absoluteString))
        #expect(encoded.absoluteString.contains("My%20File.swift"))
        #expect(try await store.locate(encoded, in: project.root).name == "My File.swift")

        let winding = project.root.appending(path: "Sources/../Sources/My File.swift")
        #expect(try await store.locate(winding, in: project.root).relativePath == "Sources/My File.swift")
    }

    @Test("What is outside the project is not read, however it is reached")
    func staysInside() async throws {
        let project = try ProjectFolder(["Sources/App.swift": "app\n"])
        let secret  = project.outside.appending(path: "secret.txt")
        try "secret".write(to: secret, atomically: true, encoding: .utf8)
        try project.link("Sources/notes.txt", to: secret)
        try project.link("Elsewhere", to: project.outside)
        let store = EditorFileStore()

        let ways = [
            secret,
            project.url("Sources/notes.txt"),
            project.url("Elsewhere/secret.txt"),
            project.root.appending(path: "../Outside/secret.txt"),
        ]
        for way in ways {
            await #expect(throws: EditorFileProblem.outsideProject) { try await store.locate(way, in: project.root) }
        }

        // A folder whose name only begins like the project's is not in it.
        let twin = project.base.appending(path: "Project 2", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: twin, withIntermediateDirectories: true)
        try "twin".write(to: twin.appending(path: "a.txt"), atomically: true, encoding: .utf8)
        await #expect(throws: EditorFileProblem.outsideProject) {
            try await store.locate(twin.appending(path: "a.txt"), in: project.root)
        }
    }

    @Test("A link that stays in the project leads to the file itself, and writing it leaves the link")
    func followsLinksInside() async throws {
        let project = try ProjectFolder(["Shared/Config.json": "{}\n"])
        try project.link("Config.json", to: project.url("Shared/Config.json"))
        let store = EditorFileStore()

        let file = try await store.locate(project.url("Config.json"), in: project.root)
        #expect(file.relativePath == "Shared/Config.json")
        let disk = try await store.read(file)
        _ = try await store.sync(file, from: EditorBaseline(disk), local: "{ }\n")

        #expect(project.text("Shared/Config.json") == "{ }\n")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: project.url("Config.json").path).hasSuffix("Shared/Config.json"))
    }

    @Test("A link put in the way of an open file is not followed, to read or to write")
    func checksAgainBeforeWriting() async throws {
        let project = try ProjectFolder(["Sources/App.swift": "app\n"])
        let victim  = project.outside.appending(path: "App.swift")
        try "private\n".write(to: victim, atomically: true, encoding: .utf8)
        let store = EditorFileStore()
        let file  = try await store.locate(project.url("Sources/App.swift"), in: project.root)
        let base  = EditorBaseline(try await store.read(file))

        // First the file itself is a link, then the folder it is in.
        try project.remove("Sources/App.swift")
        try project.link("Sources/App.swift", to: victim)
        await #expect(throws: EditorFileProblem.outsideProject) { try await store.sync(file, from: base, local: "mine\n") }
        await #expect(throws: EditorFileProblem.outsideProject) { try await store.read(file) }

        try project.remove("Sources")
        try project.link("Sources", to: project.outside)
        await #expect(throws: EditorFileProblem.outsideProject) { try await store.sync(file, from: base, local: "mine\n") }
        await #expect(throws: EditorFileProblem.outsideProject) {
            try await store.restore(file, text: "mine\n", form: TextForm(), permissions: 0o644)
        }
        #expect(try String(contentsOf: victim, encoding: .utf8) == "private\n")
    }

    @Test("A link put in the way while the text is on its way to the disk is not followed either")
    func checksAtTheLastMoment() async throws {
        let project = try ProjectFolder(["Sources/App.swift": "app\n"])
        let victim  = project.outside.appending(path: "App.swift")
        try "private\n".write(to: victim, atomically: true, encoding: .utf8)
        let store = EditorFileStore { _ in
            try? project.remove("Sources")
            try? project.link("Sources", to: project.outside)
        }
        let file = try await store.locate(project.url("Sources/App.swift"), in: project.root)
        let base = EditorBaseline(try await store.read(file))

        await #expect(throws: EditorFileProblem.outsideProject) { try await store.sync(file, from: base, local: "mine\n") }
        #expect(try String(contentsOf: victim, encoding: .utf8) == "private\n")
    }

    // MARK: What is read

    @Test("What is no text is refused with why")
    func refusesWhatIsNoText() async throws {
        let project = try ProjectFolder()
        try project.write(Data([0x7F, 0x45, 0x4C, 0x46, 0x00, 0x01]), to: "tool")
        try project.write(Data([0x61, 0xFF, 0xFE, 0x62]), to: "latin.txt")
        try project.write(Data([0xC3]), to: "cut.txt")
        try project.write(Data("a\u{0}b".utf8), to: "null.txt")
        try project.write(String(repeating: "x", count: 1_001), to: "large.txt")
        try FileManager.default.createDirectory(at: project.url("Folder"), withIntermediateDirectories: true)
        let store = EditorFileStore(sizeLimit: 1_000)

        for name in ["tool", "latin.txt", "cut.txt", "null.txt"] {
            let file = try await store.locate(project.url(name), in: project.root)
            await #expect(throws: EditorFileProblem.notText, "\(name)") { try await store.read(file) }
        }
        let large = try await store.locate(project.url("large.txt"), in: project.root)
        await #expect(throws: EditorFileProblem.tooLarge(limit: 1_000)) { try await store.read(large) }
        let folder = try await store.locate(project.url("Folder"), in: project.root)
        await #expect(throws: EditorFileProblem.notAFile) { try await store.read(folder) }

        // A line counts by its characters, not by its bytes, and ends with any break.
        let line = String(repeating: "é", count: EditorFileStore.lineLimit)
        try project.write(line + "\r" + line + "\n" + line, to: "just.txt")
        try project.write("a\n" + line + "é\n", to: "long.txt")
        let roomy = EditorFileStore()
        #expect(try await roomy.read(try await roomy.locate(project.url("just.txt"), in: project.root)).isWritable)
        let long = try await roomy.locate(project.url("long.txt"), in: project.root)
        await #expect(throws: EditorFileProblem.longLine) { try await roomy.read(long) }
        await #expect(throws: EditorFileProblem.missing) { try await store.locate(project.url("gone.txt"), in: project.root) }
        await #expect(throws: EditorFileProblem.missing) {
            try await store.locate(project.url("a.txt"), in: project.base.appending(path: "No project"))
        }
    }

    @Test("A pipe has nobody waiting at it", .timeLimit(.minutes(1)))
    func doesNotWaitAtAPipe() async throws {
        let project = try ProjectFolder()
        #expect(mkfifo(project.url("pipe").path, 0o600) == 0)
        let store = EditorFileStore()
        let pipe  = try await store.locate(project.url("pipe"), in: project.root)

        await #expect(throws: EditorFileProblem.notAFile) { try await store.read(pipe) }
    }

    // MARK: How it is written

    @Test("A file keeps its permissions, its other attributes and its mark, and has a new date")
    func keepsWhatTheFileHad() async throws {
        let project = try ProjectFolder()
        try project.write(Data([0xEF, 0xBB, 0xBF]) + Data("#!/bin/sh\r\n".utf8), to: "run.sh")
        try project.setPermissions(0o755, of: "run.sh")
        let path  = project.url("run.sh").path
        let label = Data("label".utf8)
        #expect(label.withUnsafeBytes { setxattr(path, "com.reix.test", $0.baseAddress, $0.count, 0, 0) } == 0)
        let past = Date(timeIntervalSince1970: 1_000_000_000)
        try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: path)

        let store = EditorFileStore()
        let file  = try await store.locate(project.url("run.sh"), in: project.root)
        let disk  = try await store.read(file)
        #expect(disk.text == "#!/bin/sh\n")
        #expect(disk.form == TextForm(hasMark: true, hasPairs: true))
        guard case .same(let written) = try await store.sync(file, from: EditorBaseline(disk), local: "#!/bin/zsh\n") else {
            Issue.record("It was not written")
            return
        }

        // As it is told, so that whatever others write next is seen.
        #expect(await store.isUntouched(file, since: written.stamp))
        #expect(try Data(contentsOf: project.url("run.sh")) == Data([0xEF, 0xBB, 0xBF]) + Data("#!/bin/zsh\r\n".utf8))
        #expect(try project.permissions("run.sh") == 0o755)
        #expect(getxattr(path, "com.reix.test", nil, 0, 0, 0) == label.count)
        #expect(try await store.read(file).stamp.modified > past.addingTimeInterval(1_000))
        // Nothing is left beside it.
        #expect(try FileManager.default.contentsOfDirectory(atPath: project.root.path) == ["run.sh"])
    }

    @Test("Lines that end in two characters have one of them in the editor, and both on disk")
    func keepsPairs() async throws {
        let project = try ProjectFolder(["a.txt": "one\r\ntwo\r\n"])
        let store   = EditorFileStore()
        let file    = try await store.locate(project.url("a.txt"), in: project.root)
        let disk    = try await store.read(file)
        #expect(disk.text == "one\ntwo\n" && disk.form.hasPairs)

        // Some come in with what is pasted.
        _ = try await store.sync(file, from: EditorBaseline(disk), local: "one\npasted\r\ntwo\n")
        #expect(project.text("a.txt") == "one\r\npasted\r\ntwo\r\n")
    }

    @Test("Any other line ends are left as they are", arguments: ["one\ntwo\n", "one\r\ntwo\n", "one\rtwo\r", "one\r\ntwo\r", "\r", ""])
    func leavesOtherEnds(text: String) async throws {
        let project = try ProjectFolder(["a.txt": text])
        let store   = EditorFileStore()
        let file    = try await store.locate(project.url("a.txt"), in: project.root)
        let disk    = try await store.read(file)
        #expect(Array(disk.text.utf8) == Array(text.utf8) && !disk.form.hasPairs)
        _ = try await store.sync(file, from: EditorBaseline(disk), local: text + "x")
        #expect(try Data(contentsOf: project.url("a.txt")) == Data((text + "x").utf8))
    }

    @Test("Others who end a few lines in another way changed only those, and the file is not written for that alone")
    func takesOtherEnds() async throws {
        let writes  = Mutex(0)
        let project = try ProjectFolder(["a.txt": "one\r\ntwo\r\nthree\r\n"])
        let store   = EditorFileStore { _ in writes.withLock { $0 += 1 } }
        let file    = try await store.locate(project.url("a.txt"), in: project.root)
        let base    = EditorBaseline(try await store.read(file))
        try project.write("one\r\nnew\ntwo\r\nthree\r\n", to: "a.txt")

        guard case .merged(let merge, let disk) = try await store.sync(file, from: base, local: "one\ntwo\nTHREE\n") else {
            Issue.record("The line is not seen")
            return
        }
        #expect(merge.conflicts.isEmpty && merge.text == "one\nnew\ntwo\nTHREE\n")
        #expect(disk.form.hasPairs && disk.text == "one\nnew\ntwo\nthree\n")

        _ = try await store.sync(file, from: EditorBaseline(disk), local: disk.text)
        #expect(writes.withLock(\.self) == 0 && project.text("a.txt") == "one\r\nnew\ntwo\r\nthree\r\n")
        _ = try await store.sync(file, from: EditorBaseline(merge, with: disk), local: merge.text)
        #expect(project.text("a.txt") == "one\r\nnew\r\ntwo\r\nTHREE\r\n")
    }

    @Test("A file that may not be written is not, though its folder would let it be replaced")
    func respectsReadOnlyFiles() async throws {
        let project = try ProjectFolder(["Locked.txt": "a\n"])
        try project.setPermissions(0o444, of: "Locked.txt")
        let store = EditorFileStore()
        let file  = try await store.locate(project.url("Locked.txt"), in: project.root)
        let disk  = try await store.read(file)

        #expect(!disk.isWritable)
        await #expect(throws: EditorFileProblem.notPermitted) {
            try await store.sync(file, from: EditorBaseline(disk), local: "b\n")
        }
        #expect(project.text("Locked.txt") == "a\n")
    }

    @Test("A text that is on disk already is not written again")
    func leavesTheSameAlone() async throws {
        let writes  = Mutex(0)
        let project = try ProjectFolder(["a.txt": "a\n"])
        let store   = EditorFileStore { _ in writes.withLock { $0 += 1 } }
        let file    = try await store.locate(project.url("a.txt"), in: project.root)
        let disk    = try await store.read(file)

        guard case .same(let same) = try await store.sync(file, from: EditorBaseline(disk), local: "a\n") else {
            Issue.record("It was changed")
            return
        }
        #expect(same.stamp == disk.stamp)
        #expect(writes.withLock(\.self) == 0)
    }

    @Test("Others who write between the last look and the write are not written over")
    func mergesWhatComesAtTheLastMoment() async throws {
        let project = try ProjectFolder(["a.txt": "one\ntwo\nthree\n"])
        let times   = Mutex(0)
        let written = Mutex<Date?>(nil)
        let store   = EditorFileStore(quiet: 0) { _ in
            // The first time only, after everything was checked.
            guard times.withLock({ $0 += 1; return $0 }) == 1 else { return }

            try? project.write("one\ntwo\nTHREE\n", to: "a.txt")
            written.withLock { $0 = project.changeDate(of: "a.txt") }
        }
        let file = try await store.locate(project.url("a.txt"), in: project.root)
        let base = EditorBaseline(try await store.read(file))

        guard case .merged(let merge, let disk) = try await store.sync(file, from: base, local: "ONE\ntwo\nthree\n") else {
            Issue.record("It was written over")
            return
        }
        // They have it as they wrote it, and had it at every moment since. The editor has both.
        #expect(project.text("a.txt") == "one\ntwo\nTHREE\n")
        let changed = try #require(project.changeDate(of: "a.txt"))
        #expect(changed == written.withLock(\.self))
        #expect(merge.text == "ONE\ntwo\nTHREE\n")
        #expect(merge.conflicts.isEmpty)

        guard case .same = try await store.sync(file, from: EditorBaseline(merge, with: disk), local: merge.text) else {
            Issue.record("It was not written")
            return
        }
        #expect(project.text("a.txt") == "ONE\ntwo\nTHREE\n")
    }

    @Test("What others wrote and was put aside by mistake goes back, unless they wrote again meanwhile", arguments: [false, true])
    func givesBack(isWrittenAgain: Bool) throws {
        let project = try ProjectFolder(["a.txt": "the editor's\n", "aside.txt": "theirs\n"])
        let path    = try #require(RealPath.of(project.url("a.txt").path(percentEncoded: false)))
        let aside   = try #require(RealPath.of(project.url("aside.txt").path(percentEncoded: false)))
        let given   = try EditorFileStore.stamp(at: path)
        if isWrittenAgain { try project.write("theirs, and later\n", to: "a.txt") }

        EditorFileStore.giveBack(aside, to: path, for: given)
        #expect(project.text("a.txt") == (isWrittenAgain ? "theirs, and later\n" : "theirs\n"))
    }

    @Test("A file is put back where it was only when nothing is there")
    func restores() async throws {
        let project = try ProjectFolder(["bin/run": "a\n"])
        let store   = EditorFileStore()
        let file    = try await store.locate(project.url("bin/run"), in: project.root)

        await #expect(throws: EditorFileProblem.busy) {
            try await store.restore(file, text: "mine\n", form: TextForm(), permissions: 0o755)
        }
        #expect(project.text("bin/run") == "a\n")

        try project.remove("bin/run")
        let disk = try await store.restore(file, text: "mine\n", form: TextForm(), permissions: 0o755)
        #expect(disk.text == "mine\n")
        #expect(project.text("bin/run") == "mine\n")
        #expect(try project.permissions("bin/run") == 0o755)

        try project.remove("bin")
        await #expect(throws: EditorFileProblem.missing) {
            try await store.restore(file, text: "mine\n", form: TextForm(), permissions: 0o755)
        }
    }

    // MARK: One at a time

    private nonisolated struct Tally: Sendable {
        var running: [String: Int] = [:]
        var most   : [String: Int] = [:]
        var total  = 0
    }

    @Test("However many save at once, one file is written by one at a time, and different files side by side")
    func neverWritesTwiceAtOnce() async throws {
        let project = try ProjectFolder(["a.txt": "start\n", "b.txt": "start\n"])
        let tally   = Mutex(Tally())
        let store   = EditorFileStore(quiet: 0) { file in
            tally.withLock {
                $0.running[file.name, default: 0] += 1
                $0.most[file.name] = max($0.most[file.name] ?? 0, $0.running[file.name] ?? 0)
                $0.total += 1
            }
            try? await Task.sleep(for: .milliseconds(3))
            tally.withLock { $0.running[file.name, default: 0] -= 1 }
        }
        let files = [
            try await store.locate(project.url("a.txt"), in: project.root),
            try await store.locate(project.url("b.txt"), in: project.root),
        ]

        await withTaskGroup { group in
            for index in 0..<40 {
                let file = files[index % 2]
                group.addTask { @concurrent in
                    // Each from what is there when it comes, as a document of its own would, until it is written.
                    var isWritten = false
                    while !isWritten {
                        guard let disk = try? await store.read(file),
                              let sync = try? await store.sync(file, from: EditorBaseline(disk), local: "writer \(index)\n") else { return }

                        if case .same = sync { isWritten = true }
                    }
                }
            }
        }

        let result = tally.withLock(\.self)
        #expect(result.most["a.txt"] == 1)
        #expect(result.most["b.txt"] == 1)
        #expect(result.total >= 40)
        for name in ["a.txt", "b.txt"] {
            // Whole, from one of them.
            #expect(project.text(name)?.wholeMatch(of: /writer \d+\n/) != nil)
        }
    }

    @Test("An agent that writes the same file all the time never has a line written over", .timeLimit(.minutes(1)))
    func losesNothingToOthers() async throws {
        let project = try ProjectFolder(["a.txt": (0..<40).map { "line \($0)" }.joined(separator: "\n")])
        let store   = EditorFileStore(quiet: 0)
        let file    = try await store.locate(project.url("a.txt"), in: project.root)
        var base    = EditorBaseline(try await store.read(file))
        var local   = base.text

        @Sendable
        nonisolated func setting(_ line: Int, to words: String, in text: String) -> String {
            var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            lines[line] = words
            return lines.joined(separator: "\n")
        }

        // It has the upper half, the person the lower one.
        let agent = Task { @concurrent in
            for round in 0..<60 {
                // The two change places at once: there is never a moment without the file.
                guard var text = project.text("a.txt") else {
                    Issue.record("The file was gone")
                    continue
                }
                // What it wrote last can be out of the file for an instant, as `EditorFileStore.replace` says. It comes back.
                var looks = 0
                while round > 0, !text.contains("agent \(round - 1)\n"), looks < 500 {
                    try? await Task.sleep(for: .milliseconds(1))
                    text   = project.text("a.txt") ?? text
                    looks += 1
                }
                #expect(looks < 500, "What it wrote in round \(round - 1) is gone")
                try? project.write(setting(round % 20, to: "agent \(round)", in: text), to: "a.txt")
                try? await Task.sleep(for: .milliseconds(1))
            }
        }
        for round in 0..<60 {
            local = setting(20 + round % 20, to: "person \(round)", in: local)
            var isWritten = false
            while !isWritten {
                switch try await store.sync(file, from: base, local: local) {
                case .same(let disk):
                    base      = EditorBaseline(disk)
                    isWritten = true
                case .merged(let merge, let disk):
                    base  = EditorBaseline(merge, with: disk)
                    local = merge.text
                    // It may write a line of the person's back as it read it. That is for the person to say.
                    for conflict in merge.conflicts.reversed() { base.settle(conflict.baseRange, as: conflict.external) }
                }
            }
        }
        await agent.value

        let last = try #require(project.text("a.txt")).split(separator: "\n", omittingEmptySubsequences: false)
        #expect(last.count == 40)
        for line in 0..<20 { #expect(last[line] == "agent \(40 + line)") }
    }
}
