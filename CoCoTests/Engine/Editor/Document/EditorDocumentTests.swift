import AppKit
import Foundation
import Synchronization
import Testing
@testable import CoCo

@MainActor
@Suite("Editor document")
struct EditorDocumentTests {

    nonisolated static let text = "one\ntwo\nthree\nfour\nfive\n"

    /// A project with one file, open.
    struct Bench {

        let project : ProjectFolder
        let document: EditorDocument
        let writes  = Writes()

        nonisolated final class Writes: Sendable {
            private let count = Mutex(0)
            var total: Int { count.withLock(\.self) }
            func add() { count.withLock { $0 += 1 } }
        }

        init(
            _ text   : String = EditorDocumentTests.text,
            isPreview: Bool = false,
            quiet    : TimeInterval = 0.05,
            now      : @escaping () -> Date = { Date() },
            willWrite: (@Sendable (ProjectFolder) async -> Void)? = nil
        ) async throws {
            let project = try ProjectFolder(["a.txt": text])
            let writes  = writes
            self.project = project
            document = EditorDocument(
                url      : project.url("a.txt"),
                folder   : project.root,
                files    : EditorFileStore(quiet: quiet) { [weak project] _ in
                    writes.add()
                    if let project { await willWrite?(project) }
                },
                isPreview: isPreview,
                now      : now
            )
            await document.open()
            try #require(document.phase == .open)
        }

        var shown: String { document.storage.string }
        var disk : String? { project.text("a.txt") }

        /// As typing does it.
        func type(_ text: String, over words: String) {
            let range = (document.storage.string as NSString).range(of: words)
            document.storage.replaceCharacters(in: range, with: text)
        }

        func wait(
            sourceLocation: SourceLocation = #_sourceLocation,
            until isDone  : () -> Bool
        ) async throws {
            let deadline = ContinuousClock.now + .seconds(10)
            while !isDone() {
                try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
                try await Task.sleep(for: .milliseconds(10))
            }
        }

        /// Has both sides write all of the file anew.
        func write(_ mine: String, _ theirs: String) async throws {
            document.storage.replaceCharacters(in: NSRange(location: 0, length: document.storage.length), with: mine)
            try project.write(theirs, to: "a.txt")
            await document.save()
        }

        /// Long enough for anything that was going to be written to be.
        func rest() async throws {
            try await Task.sleep(for: .milliseconds(900))
        }
    }

    // MARK: Saving

    @Test("A burst of typing is written once, a moment after it stops")
    func savesAfterAPause() async throws {
        let bench = try await Bench()
        #expect(bench.document.saveState == .saved)

        for index in 0..<12 {
            bench.document.storage.replaceCharacters(in: NSRange(location: index, length: 0), with: "x")
            #expect(bench.document.saveState == .edited)
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(bench.disk == Self.text)
        try await bench.wait { bench.document.saveState == .saved }

        #expect(bench.disk == String(repeating: "x", count: 12) + Self.text)
        #expect(bench.writes.total == 1)
        try await bench.rest()
        // Its own write is not news.
        #expect(bench.writes.total == 1)
        #expect(bench.document.hunks.isEmpty)
    }

    @Test("Saving by hand does not wait, and what is typed meanwhile is saved too")
    func savesAtOnce() async throws {
        let bench = try await Bench()
        bench.type("ONE", over: "one")
        let began = ContinuousClock.now
        await bench.document.save()

        #expect(ContinuousClock.now - began < .milliseconds(450))
        #expect(bench.disk == "ONE\ntwo\nthree\nfour\nfive\n")
        #expect(bench.document.saveState == .saved)

        bench.type("TWO", over: "two")
        async let first: Void = bench.document.save()
        await Task.yield()
        bench.type("THREE", over: "three")
        await first
        await bench.document.save()
        #expect(bench.disk == "ONE\nTWO\nTHREE\nfour\nfive\n")
        #expect(bench.document.saveState == .saved)
    }

    @Test("A text that is as it was again is not written")
    func undoneIsSaved() async throws {
        let bench = try await Bench()
        bench.type("x", over: "one")
        bench.type("one", over: "x")
        #expect(bench.document.isUnsaved)
        await bench.document.save()

        #expect(!bench.document.isUnsaved)
        #expect(bench.writes.total == 0)
    }

    @Test("A file that can not be written says so and keeps what was typed")
    func tellsWhatFails() async throws {
        let bench = try await Bench()
        try bench.project.setPermissions(0o444, of: "a.txt")
        bench.type("ONE", over: "one")
        await bench.document.save()

        #expect(bench.document.problem == .notPermitted)
        #expect(bench.document.isUnsaved)
        #expect(bench.shown.hasPrefix("ONE"))

        try bench.project.setPermissions(0o644, of: "a.txt")
        await bench.document.save()
        #expect(bench.document.saveState == .saved)
        #expect(bench.document.problem == nil)
        #expect(bench.disk?.hasPrefix("ONE") == true)
    }

    // MARK: Written by others

    @Test("A file nobody edits here follows the disk, and says which lines changed")
    func followsTheDisk() async throws {
        let bench = try await Bench()
        bench.document.activeAgent = { .claudeCode }
        try bench.project.write("zero\none\ntwo\nthree\nfour\nFIVE\n", to: "a.txt")
        try await bench.wait { bench.shown == "zero\none\ntwo\nthree\nfour\nFIVE\n" }

        #expect(bench.document.saveState == .saved)
        #expect(bench.document.lastAgentRanges == [0..<1, 5..<6])
        #expect(bench.document.hunks.map(\.before) == ["", "five\n"])
        #expect(bench.document.hunks.map(\.after) == ["zero\n", "FIVE\n"])
        #expect(bench.document.hunks.allSatisfy { $0.provider == .claudeCode })
        #expect(bench.writes.total == 0)

        // It is followed after it was replaced, and when it is written in place.
        let handle = try FileHandle(forWritingTo: bench.project.url("a.txt"))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("six\n".utf8))
        try handle.close()
        try await bench.wait { bench.shown.hasSuffix("six\n") }
        #expect(bench.document.lastAgentRanges.last == 6..<7)
    }

    @Test("Lines of an agent and lines of the person come together, are saved, and nobody is asked")
    func mergesBothSides() async throws {
        let bench = try await Bench()
        bench.type("ONE", over: "one")
        try bench.project.write("one\ntwo\nthree\nfour\nFIVE\nsix\n", to: "a.txt")
        try await bench.wait { bench.disk == "ONE\ntwo\nthree\nfour\nFIVE\nsix\n" }

        #expect(bench.shown == "ONE\ntwo\nthree\nfour\nFIVE\nsix\n")
        try await bench.wait { bench.document.saveState == .saved }
        #expect(bench.document.conflicts.isEmpty)
        #expect(bench.document.lastAgentRanges == [4..<6])

        // The lines stay known as those over them grow.
        bench.type("ONE\nand a half", over: "ONE")
        #expect(bench.document.lastAgentRanges == [5..<7])
    }

    @Test("Again and again from both sides, everything is in the file in the end")
    func keepsUpWithAnAgent() async throws {
        let bench = try await Bench((0..<30).map { "line \($0)\n" }.joined())
        for round in 0..<6 {
            bench.type("person \(round)\n", over: "line \(round)\n")
            // It reads the file and writes it with a line of its own.
            let lines = try #require(bench.disk).replacing("line \(29 - round)\n", with: "agent \(round)\n")
            try bench.project.write(lines, to: "a.txt")
            try await bench.wait { bench.shown.contains("agent \(round)\n") }
            await bench.document.save()
        }
        try await bench.wait { bench.document.saveState == .saved }

        #expect(bench.disk == bench.shown)
        for round in 0..<6 {
            #expect(bench.shown.contains("person \(round)\n"))
            #expect(bench.shown.contains("agent \(round)\n"))
        }
        #expect(bench.document.conflicts.isEmpty)
    }

    // MARK: Conflicts

    /// Both sides changed the third line, and each another one.
    private func conflicted() async throws -> Bench {
        let bench = try await Bench()
        bench.document.activeAgent = { .claudeCode }
        bench.type("ONE", over: "one")
        bench.type("mine", over: "three")
        try bench.project.write("one\ntwo\ntheirs\nfour\nFIVE\n", to: "a.txt")
        try await bench.wait { !bench.document.conflicts.isEmpty }
        return bench
    }

    @Test("Lines both changed stop the saving of this file until somebody chooses")
    func pausesOnConflict() async throws {
        let bench = try await conflicted()

        #expect(bench.shown == "ONE\ntwo\nmine\nfour\nFIVE\n")
        #expect(bench.document.conflictedRanges == [2..<3])
        #expect(bench.document.conflicts.map(\.external) == ["theirs\n"])
        #expect(bench.document.conflicts.map(\.provider) == [.claudeCode])
        #expect(bench.document.isUnsaved)
        let id = try #require(bench.document.conflicts.first).id

        // Neither what goes on being typed nor saving by hand writes over the other side.
        bench.type("ONE\nmore", over: "ONE")
        await bench.document.save()
        try await bench.rest()
        #expect(bench.disk == "one\ntwo\ntheirs\nfour\nFIVE\n")
        #expect(bench.writes.total == 0)
        #expect(bench.document.conflictedRanges == [3..<4])
        #expect(bench.document.isUnsaved)

        // It is the same choice as before, also with more typed in the lines, and whoever is at work by now.
        bench.document.activeAgent = { nil }
        bench.type("mine\nstill", over: "mine")
        await bench.document.save()
        #expect(bench.document.conflicts.map(\.id) == [id] && bench.document.conflicts.first?.provider == .claudeCode)
        #expect(bench.document.conflicts.map(\.local) == ["mine\nstill\n"])
    }

    @Test("Mine are kept in the lines both changed, and the rest of both sides stays")
    func keepsMine() async throws {
        let bench = try await conflicted()
        await bench.document.resolve(favoring: .local)

        #expect(bench.document.conflicts.isEmpty)
        #expect(bench.document.saveState == .saved)
        #expect(bench.disk == "ONE\ntwo\nmine\nfour\nFIVE\n")

        bench.type("TWO", over: "two")
        await bench.document.save()
        #expect(bench.disk == "ONE\nTWO\nmine\nfour\nFIVE\n")
    }

    @Test("Theirs are taken in the lines both changed, and the rest of both sides stays")
    func acceptsTheirs() async throws {
        let bench = try await conflicted()
        await bench.document.resolve(favoring: .external)

        #expect(bench.document.conflicts.isEmpty)
        #expect(bench.document.saveState == .saved)
        #expect(bench.shown == "ONE\ntwo\ntheirs\nfour\nFIVE\n")
        #expect(bench.disk == bench.shown)
        // They are the agent's now, as its other lines are.
        let hunk = try #require(bench.document.hunks.last)
        #expect(hunk.before == "mine\n" && hunk.after == "theirs\n" && hunk.provider == .claudeCode)
        #expect(bench.document.lastAgentRanges.last == 2..<3)
    }

    @Test("Each place is chosen for by itself, and the file is written once none is left")
    func choosesEach() async throws {
        let bench = try await Bench()
        bench.type("ONE", over: "one")
        bench.type("", over: "three\n")
        bench.type("FIVE", over: "five")
        try bench.project.write("1\ntwo\n3 and\na half\nfour\n5\n", to: "a.txt")
        try await bench.wait { bench.document.conflicts.count == 3 }
        #expect(bench.shown == "ONE\ntwo\nfour\nFIVE\n")
        #expect(bench.document.conflictedRanges == [0..<1, 2..<2, 3..<4])
        let ids = bench.document.conflicts.map(\.id)

        // Lines that are not here any more come back where they were.
        await bench.document.resolve(ids[1], favoring: .external)
        #expect(bench.shown == "ONE\ntwo\n3 and\na half\nfour\nFIVE\n")
        #expect(bench.document.conflicts.map(\.id) == [ids[0], ids[2]])
        #expect(bench.document.conflictedRanges == [0..<1, 5..<6])

        await bench.document.resolve(ids[0], favoring: .local)
        try await bench.rest()
        #expect(bench.document.conflicts.map(\.id) == [ids[2]] && bench.document.isUnsaved)
        #expect(bench.writes.total == 0 && bench.disk == "1\ntwo\n3 and\na half\nfour\n5\n")

        // One that was chosen for already is not chosen for again.
        await bench.document.resolve(ids[0], favoring: .external)
        #expect(bench.document.conflicts.map(\.id) == [ids[2]])

        await bench.document.resolve(ids[2], favoring: .external)
        #expect(bench.document.conflicts.isEmpty && bench.document.saveState == .saved)
        #expect(bench.disk == "ONE\ntwo\n3 and\na half\nfour\n5\n" && bench.shown == bench.disk)
    }

    @Test("A choice is for the lines that were on screen, not for others that came since", arguments: [
        EditorConflict.Side.local, .external,
    ])
    func asksAgain(side: EditorConflict.Side) async throws {
        let bench = try await conflicted()
        let id    = try #require(bench.document.conflicts.first).id
        // It is not known here yet as the choice is made.
        try bench.project.write("one\ntwo\ntheirs again\nfour\nFIVE\n", to: "a.txt")
        await bench.document.resolve(favoring: side)

        let again = try #require(bench.document.conflicts.first)
        #expect(bench.document.conflicts.count == 1 && again.external == "theirs again\n" && again.id != id)
        #expect(bench.shown == "ONE\ntwo\nmine\nfour\nFIVE\n")
        #expect(bench.disk == "one\ntwo\ntheirs again\nfour\nFIVE\n")

        await bench.document.resolve(again.id, favoring: side)
        #expect(bench.disk == "ONE\ntwo\n\(side == .local ? "mine" : "theirs again")\nfour\nFIVE\n")
        #expect(bench.document.saveState == .saved)
    }

    /// Twelve lines with some of them gone, others written over and some put between them.
    func edited(_ mark: String, _ chance: inout SeededGenerator) -> String {
        var lines = Self.dozen
        for index in 0..<Int.random(in: 3...8, using: &chance) {
            let place = Int.random(in: 0..<lines.count, using: &chance)
            switch Int.random(in: 0..<4, using: &chance) {
            case 0 where lines.count > 4: lines.remove(at: place)
            case 1                      : lines.insert("\(mark) \(index)\n", at: place)
            default                     : lines[place] = "\(mark) \(index)\n"
            }
        }
        return lines.joined()
    }

    nonisolated static let dozen = (0..<12).map { "line \($0)\n" }

    @Test("Whatever is chosen where, the file has that and all else that both sides wrote")
    func choosesAtRandom() async throws {
        var chance  = SeededGenerator(seed: 11)
        var choices = 0
        for round in 0..<400 {
            let bench = try await Bench(Self.dozen.joined(), quiet: 0)
            let (mine, theirs) = (edited("mine", &chance), edited("theirs", &chance))
            let merge  = LineMerge(base: bench.shown, local: mine, external: theirs)
            let wanted = NSMutableString(string: merge.text)
            var sides  : [(EditorConflict.ID, EditorConflict.Side)] = []
            try await bench.write(mine, theirs)
            #expect(bench.document.conflicts.count == merge.conflicts.count, "round \(round)")
            for (conflict, found) in zip(bench.document.conflicts, merge.conflicts).reversed() {
                let side: EditorConflict.Side = Bool.random(using: &chance) ? .local : .external
                if side == .external { wanted.replaceCharacters(in: found.mergedRange, with: found.external) }
                sides.append((conflict.id, side))
            }
            choices += sides.count
            for (id, side) in sides.shuffled(using: &chance) { await bench.document.resolve(id, favoring: side) }

            #expect(bench.shown == wanted as String, "round \(round)")
            #expect(bench.disk == bench.shown && bench.document.saveState == .saved, "round \(round)")
        }
        #expect(choices > 400)
    }

    @Test("Choices come to an end while both sides go on writing")
    func choosesMeanwhile() async throws {
        var chance = SeededGenerator(seed: 12)
        for round in 0..<200 {
            let bench = try await Bench(Self.dozen.joined(), quiet: 0)
            try await bench.write(edited("mine", &chance), edited("theirs", &chance))
            var turn = 0
            while let next = bench.document.conflicts.randomElement(using: &chance), turn < 60 {
                turn += 1
                let text  = bench.document.storage.mutableString
                let place = NSRange(location: Int.random(in: 0...text.length, using: &chance), length: 0)
                let start = NSRange(location: text.lineRange(for: place).location, length: 0)
                switch Int.random(in: 0..<4, using: &chance) {
                case 0: text.replaceCharacters(in: start, with: "typed \(turn)\n")
                case 1: text.replaceCharacters(in: place, with: "-")
                case 2 where turn < 10: try bench.project.write((bench.disk ?? "") + "written \(turn)\n", to: "a.txt")
                default: break
                }
                await bench.document.resolve(next.id, favoring: Bool.random(using: &chance) ? .local : .external)
            }
            await bench.document.save()

            #expect(bench.document.conflicts.isEmpty && bench.document.saveState == .saved, "round \(round)")
            #expect(bench.disk == bench.shown, "round \(round)")
        }
    }

    @Test("A conflict that the other side takes back is none")
    func conflictGoesAway() async throws {
        let bench = try await conflicted()
        try bench.project.write("one\ntwo\nthree\nfour\nFIVE\n", to: "a.txt")
        try await bench.wait { bench.document.conflicts.isEmpty && bench.document.saveState == .saved }

        #expect(bench.disk == "ONE\ntwo\nmine\nfour\nFIVE\n")
    }

    // MARK: Taken away

    @Test("A file that becomes something else keeps its text here, unsaved only if something was typed")
    func survivesGarbage() async throws {
        let bench = try await Bench()
        try bench.project.write(Data([0x7F, 0x45, 0x4C, 0x46, 0x00]), to: "a.txt")
        try await bench.wait { bench.document.problem == .notText }
        #expect(bench.shown == Self.text)
        #expect(!bench.document.isUnsaved)

        // A line that would stop the editor is not let in either.
        try bench.project.write(String(repeating: "x", count: EditorFileStore.lineLimit + 1), to: "a.txt")
        try await bench.wait { bench.document.problem == .longLine }
        bench.type("ONE", over: "one")
        await bench.document.save()
        #expect(bench.document.isUnsaved)
        #expect(bench.disk?.hasPrefix("xxx") == true)

        try bench.project.write("one\ntwo\nthree\nfour\nFIVE\n", to: "a.txt")
        try await bench.wait { bench.document.problem == nil && bench.document.saveState == .saved }
        #expect(bench.disk == "ONE\ntwo\nthree\nfour\nFIVE\n")
    }

    @Test("A file that is gone keeps its text here, comes back by itself, and can be put back")
    func survivesDeletion() async throws {
        let bench = try await Bench()
        try bench.project.remove("a.txt")
        try await bench.wait { bench.document.isMissing }
        #expect(bench.shown == Self.text)

        // Nothing brings it back but the person or who took it.
        bench.type("ONE", over: "one")
        await bench.document.save()
        try await bench.rest()
        #expect(bench.disk == nil)
        #expect(bench.document.isUnsaved)

        try bench.project.write("one\ntwo\nthree\nfour\nFIVE\n", to: "a.txt")
        try await bench.wait { !bench.document.isMissing && bench.document.saveState == .saved }
        #expect(bench.disk == "ONE\ntwo\nthree\nfour\nFIVE\n")

        try bench.project.setPermissions(0o755, of: "a.txt")
        try await bench.rest()
        try bench.project.remove("a.txt")
        try await bench.wait { bench.document.isMissing }
        await bench.document.restore()
        #expect(!bench.document.isMissing)
        #expect(bench.disk == bench.shown)
        #expect(try bench.project.permissions("a.txt") == 0o755)

        // And it is followed from then on.
        try bench.project.write("new\n", to: "a.txt")
        try await bench.wait { bench.shown == "new\n" }
    }

    // MARK: Looking

    @Test("A quick look follows the file and never writes it")
    func previews() async throws {
        let bench = try await Bench(isPreview: true)
        try bench.project.write("changed\n", to: "a.txt")
        try await bench.wait { bench.shown == "changed\n" }
        await bench.document.save()
        #expect(bench.writes.total == 0)
    }

    @Test("A file that can not be shown says why, and is tried again when it is asked for")
    func tellsWhy() async throws {
        let project  = try ProjectFolder()
        let document = EditorDocument(url: project.url("late.txt"), folder: project.root, files: EditorFileStore())
        await document.open()
        #expect(document.phase == .failed(.missing))
        #expect(document.name == "late.txt")

        try project.write("here\n", to: "late.txt")
        await document.open()
        #expect(document.phase == .open)
        #expect(document.storage.string == "here\n")
    }

    @Test("What others wrote goes through what shows the text, in one step, and a line waits for it")
    func usesItsSurface() async throws {
        let bench   = try await Bench()
        let surface = StubSurface(bench.document.storage)
        bench.document.reveal(line: 4)
        bench.document.attach(surface)
        #expect(surface.revealed == [4])

        try bench.project.write("ONE\ntwo\nthree\nfour\nFIVE\n", to: "a.txt")
        try await bench.wait { bench.shown == "ONE\ntwo\nthree\nfour\nFIVE\n" }
        #expect(surface.applied == [[
            TextEdit(range: NSRange(location: 0, length: 4), text: "ONE\n"),
            TextEdit(range: NSRange(location: 19, length: 5), text: "FIVE\n"),
        ]])

        surface.selection = NSRange(location: 4, length: 8)
        #expect(bench.document.activeLines == 1..<3)
        surface.selection = NSRange(location: 5, length: 0)
        #expect(bench.document.activeLines == 1..<2)
    }

    @Test("What others wrote waits for a word that is being composed, and is not written over meanwhile")
    func waitsForAWord() async throws {
        let bench   = try await Bench()
        let surface = StubSurface(bench.document.storage)
        bench.document.attach(surface)
        surface.isComposing = true
        bench.type("fou", over: "four")
        try bench.project.write("two\nthree\nfour\nfive\n", to: "a.txt")
        try await bench.rest()
        #expect(surface.applied.isEmpty && bench.document.saveState == .edited)
        #expect(bench.disk == "two\nthree\nfour\nfive\n")

        surface.isComposing = false
        try await bench.wait { bench.document.saveState == .saved }
        #expect(bench.disk == "two\nthree\nfou\nfive\n" && bench.shown == bench.disk)
    }

    @Test("A document that is let go of is gone")
    func isFreed() async throws {
        let project = try ProjectFolder(["a.txt": Self.text])
        weak var gone: EditorDocument?
        do {
            let document = EditorDocument(url: project.url("a.txt"), folder: project.root, files: EditorFileStore())
            await document.open()
            document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "x")
            await document.save()
            gone = document
        }
        try await Task.sleep(for: .milliseconds(200))
        #expect(gone == nil)
    }
}
