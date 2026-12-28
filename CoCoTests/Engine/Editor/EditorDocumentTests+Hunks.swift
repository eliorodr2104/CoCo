import Foundation
import Synchronization
import Testing
@testable import CoCo

/// What others wrote, taken back change by change.
extension EditorDocumentTests {

    private func undo(_ words: String, in document: EditorDocument) async throws {
        await document.undo(try #require(document.offered.first { $0.after == words || $0.before == words }).id)
    }

    @Test("One change is taken back, and neither the person's lines nor the agent's others are")
    func undoesOne() async throws {
        let bench = try await Bench()
        bench.document.activeAgent = { .codex }
        bench.type("TWO", over: "two")
        try bench.project.write("ONE\ntwo\nthree\nfour\nFIVE\nsix\n", to: "a.txt")
        await bench.document.save()
        #expect(bench.shown == "ONE\nTWO\nthree\nfour\nFIVE\nsix\n" && bench.disk == bench.shown)
        #expect(bench.document.offered.map(\.after) == ["ONE\n", "FIVE\nsix\n"])

        // Typed after it, over it and on the line next to it.
        bench.type("THREE", over: "three")
        try await undo("ONE\n", in: bench.document)
        #expect(bench.shown == "one\nTWO\nTHREE\nfour\nFIVE\nsix\n")
        #expect(bench.disk == bench.shown && bench.document.saveState == .saved)
        #expect(bench.document.offered.map(\.after) == ["FIVE\nsix\n"])
        #expect(bench.document.lastAgentRanges == [4..<6])

        try await undo("FIVE\nsix\n", in: bench.document)
        #expect(bench.disk == "one\nTWO\nTHREE\nfour\nfive\n" && bench.shown == bench.disk)
        #expect(bench.document.hunks.isEmpty && bench.document.glow.lights.isEmpty)
        // What was taken back is not news to anyone.
        try await bench.rest()
        #expect(bench.document.hunks.isEmpty)
    }

    @Test("The person's newer lines come back one by one from under a file an agent wrote whole from an older copy")
    func undoesAStaleRewrite() async throws {
        let bench = try await Bench(Self.dozen.joined())
        // The agent reads the file, and the person goes on.
        let copy = try #require(bench.disk)
        bench.type("mine 2\n", over: "line 2\n")
        bench.type("line 5\nmine 5 and a half\n", over: "line 5\n")
        bench.type("", over: "line 8\n")
        await bench.document.save()
        let newer = bench.shown

        try bench.project.write(copy.replacing("line 10\n", with: "theirs 10\n"), to: "a.txt")
        try await bench.wait { bench.document.hunks.count == 4 }
        #expect(bench.shown == copy.replacing("line 10\n", with: "theirs 10\n") && bench.document.conflicts.isEmpty)

        for (before, after) in [("mine 2\n", "line 2\n"), ("mine 5 and a half\n", ""), ("", "line 8\n")] {
            let hunk = try #require(bench.document.offered.first { $0.before == before && $0.after == after })
            await bench.document.undo(hunk.id)
            #expect(before.isEmpty ? !bench.shown.contains(after) : bench.shown.contains(before))
            #expect(bench.disk == bench.shown)
        }
        #expect(bench.shown == newer.replacing("line 10\n", with: "theirs 10\n"))
        #expect(bench.document.offered.map(\.after) == ["theirs 10\n"])
    }

    @Test("A change is taken back while there is something else to choose between, and nothing is written before that is done")
    func undoesBesideAConflict() async throws {
        let bench = try await Bench()
        bench.type("ONE", over: "one")
        bench.type("mine", over: "three")
        let theirs = "one\ntwo\ntheirs\nfour\nFIVE\n"
        try bench.project.write(theirs, to: "a.txt")
        try await bench.wait { !bench.document.conflicts.isEmpty }
        let conflict = try #require(bench.document.conflicts.first)

        try await undo("FIVE\n", in: bench.document)
        #expect(bench.shown == "ONE\ntwo\nmine\nfour\nfive\n" && bench.disk == theirs)
        #expect(bench.document.conflicts.map(\.id) == [conflict.id] && bench.document.hunks.isEmpty)
        #expect(bench.document.isUnsaved && bench.writes.total == 0)

        // What the person takes there is not one more change to take back, but is seen to be new.
        await bench.document.resolve(conflict.id, favoring: .external)
        #expect(bench.disk == "ONE\ntwo\ntheirs\nfour\nfive\n" && bench.shown == bench.disk)
        #expect(bench.document.offered.isEmpty && bench.document.hunks.map(\.after) == ["theirs\n"])
        #expect(bench.document.glow.lights.count == 1)
    }

    @Test("What an agent writes in the middle of it is kept, and the file is never written over")
    func undoesWhileAnAgentWrites() async throws {
        let isDone = Mutex(false)
        let bench  = try await Bench(Self.dozen.joined(), willWrite: { project in
            // Right before the file is replaced with what was taken back.
            guard !isDone.withLock({ done in defer { done = true }; return done }) else { return }

            try? project.write((project.text("a.txt") ?? "").replacing("line 9\n", with: "theirs 9\n"), to: "a.txt")
        })
        try bench.project.write(Self.dozen.joined().replacing("line 3\n", with: "theirs 3\n"), to: "a.txt")
        try await bench.wait { !bench.document.offered.isEmpty }
        #expect(bench.writes.total == 0)

        try await undo("theirs 3\n", in: bench.document)
        #expect(bench.shown == Self.dozen.joined().replacing("line 9\n", with: "theirs 9\n"))
        #expect(bench.disk == bench.shown && bench.document.saveState == .saved)
        #expect(bench.document.offered.map(\.after) == ["theirs 9\n"])
        // It was about to be written twice.
        #expect(bench.writes.total == 2)
    }

    @Test("Several at once, with more typed meanwhile, are written one after the other, and all of it is in the file")
    func undoesInTurn() async throws {
        let inside = Mutex((now: 0, most: 0))
        let bench  = try await Bench(Self.dozen.joined(), willWrite: { _ in
            inside.withLock { $0 = ($0.now + 1, max($0.most, $0.now + 1)) }
            try? await Task.sleep(for: .milliseconds(30))
            inside.withLock { $0.now -= 1 }
        })
        let theirs = Self.dozen.enumerated().map { $0.isMultiple(of: 3) ? "theirs \($0)\n" : $1 }.joined()
        try bench.project.write(theirs, to: "a.txt")
        try await bench.wait { bench.document.offered.count == 4 }

        await withTaskGroup { group in
            for hunk in bench.document.offered.dropLast() {
                group.addTask { @MainActor in await bench.document.undo(hunk.id) }
            }
            group.addTask { @MainActor in
                for index in 0..<10 {
                    bench.type("line 4\ntyped \(index)\n", over: "line 4\n")
                    try? await Task.sleep(for: .milliseconds(7))
                }
            }
        }
        await bench.document.save()

        let typed = (0..<10).reversed().map { "typed \($0)\n" }.joined()
        #expect(bench.shown == Self.dozen.joined().replacing("line 9\n", with: "theirs 9\n").replacing("line 4\n", with: "line 4\n\(typed)"))
        #expect(bench.disk == bench.shown && bench.document.saveState == .saved)
        #expect(inside.withLock { $0.most } == 1)
    }

    @Test("Lines an agent wrote twice go back one step at a time, the last first")
    func undoesInLayers() async throws {
        let bench = try await Bench()
        for word in ["ONE", "1"] {
            try bench.project.write("\(word)\ntwo\nthree\nfour\nfive\n", to: "a.txt")
            try await bench.wait { bench.shown.hasPrefix(word) }
        }
        #expect(bench.document.hunks.map(\.after) == ["ONE\n", "1\n"] && bench.document.offered.map(\.after) == ["1\n"])

        // One that is under another is not taken back from under it.
        let first = try #require(bench.document.hunks.first)
        await bench.document.undo(first.id)
        #expect(bench.shown.hasPrefix("1\n"))
        try await undo("1\n", in: bench.document)
        #expect(bench.shown.hasPrefix("ONE\n") && bench.document.offered.map(\.id) == [first.id])
        try await undo("ONE\n", in: bench.document)
        #expect(bench.disk == Self.text && bench.document.hunks.isEmpty)
    }

    @Test("Lines an agent deleted one after the other come back in their order, whichever is the first to", arguments: [
        ["two\n", "three\n", "four\n"], ["four\n", "three\n", "two\n"], ["three\n", "two\n", "four\n"],
    ])
    func undoesDeletions(order: [String]) async throws {
        for back in [order, order.reversed()] {
            let bench = try await Bench()
            var text  = Self.text
            for line in order {
                text = text.replacing(line, with: "")
                try bench.project.write(text, to: "a.txt")
                try await bench.wait { bench.shown == text }
            }
            #expect(bench.document.offered.map(\.before) == order)
            for line in back { try await undo(line, in: bench.document) }
            #expect(bench.disk == Self.text && bench.document.hunks.isEmpty)
        }
    }

    @Test("Lines an agent went back to within its own are taken back by themselves, or with all of them")
    func undoesWithin() async throws {
        func layered() async throws -> Bench {
            let bench = try await Bench()
            for text in ["one\na\nb\nc\nfive\n", "one\na\nB\nc\nfive\n", "one\na\nB\nfive\n"] {
                try bench.project.write(text, to: "a.txt")
                try await bench.wait { bench.shown == text }
            }
            #expect(bench.document.offered.map(\.after) == ["a\nb\nc\n", "B\n", ""])
            #expect(bench.document.lastAgentRanges == [1..<3, 2..<3, 3..<3])
            return bench
        }

        // Only the last step, and then the one before.
        var bench = try await layered()
        try await undo("c\n", in: bench.document)
        #expect(bench.shown == "one\na\nB\nc\nfive\n" && bench.document.lastAgentRanges == [1..<4, 2..<3])
        try await undo("b\n", in: bench.document)
        #expect(bench.shown == "one\na\nb\nc\nfive\n")
        try await undo("a\nb\nc\n", in: bench.document)
        #expect(bench.disk == Self.text && bench.document.hunks.isEmpty)

        // All of it at once, with what came later in it.
        bench = try await layered()
        try await undo("a\nb\nc\n", in: bench.document)
        #expect(bench.disk == Self.text && bench.document.hunks.isEmpty && bench.document.glow.lights.isEmpty)

        // What is kept of it does not keep the rest from being taken back.
        bench = try await layered()
        bench.document.keep(try #require(bench.document.offered.first { $0.after == "B\n" }).id)
        #expect(bench.document.offered.map(\.after) == ["a\nb\nc\n", ""])
        try await undo("a\nb\nc\n", in: bench.document)
        #expect(bench.disk == Self.text && bench.document.hunks.isEmpty)
    }

    @Test("A change that is kept says no more, nor does what is under it, and the text stays")
    func keeps() async throws {
        let bench = try await Bench()
        for text in ["ONE\ntwo\nthree\nfour\nFIVE\n", "1\ntwo\nthree\nfour\nFIVE\n"] {
            try bench.project.write(text, to: "a.txt")
            try await bench.wait { bench.shown == text }
        }
        let last = try #require(bench.document.offered.last)
        #expect(last.after == "1\n" && bench.document.hunks.count == 3)
        bench.document.keep(last.id)
        #expect(bench.document.hunks.map(\.after) == ["FIVE\n"] && bench.document.glow.lights.count == 1)
        bench.document.keepAll()
        #expect(bench.document.hunks.isEmpty && bench.document.glow.lights.isEmpty)
        #expect(bench.shown == "1\ntwo\nthree\nfour\nFIVE\n" && bench.document.saveState == .saved && bench.writes.total == 0)
    }

    @Test("There is nothing to take back once the lines are gone, or as before again")
    func forgetsWhatIsGone() async throws {
        let bench = try await Bench()
        try bench.project.write("ONE\nthree\nfour\nFIVE\nsix\n", to: "a.txt")
        try await bench.wait { bench.shown.hasSuffix("six\n") }
        #expect(bench.document.offered.map(\.before) == ["one\ntwo\n", "five\n"])

        bench.type("one\ntwo\n", over: "ONE\n")
        #expect(bench.document.offered.map(\.before) == ["five\n"])
        bench.type("", over: "FIVE\nsix\n")
        #expect(bench.document.hunks.isEmpty && bench.document.glow.isIdle)

        // Lines that were deleted, and are back.
        await bench.document.save()
        try bench.project.write("one\ntwo\nfour\n", to: "a.txt")
        try await bench.wait { bench.document.offered.map(\.before) == ["three\n"] }
        bench.document.storage.replaceCharacters(in: NSRange(location: 8, length: 0), with: "three\n")
        #expect(bench.shown == "one\ntwo\nthree\nfour\n" && bench.document.hunks.isEmpty)
    }

    @Test("They are not kept for good: as others write again, the old ones go, and there are never more than so many")
    func forgetsInTime() async throws {
        let clock = Mutex(Date(timeIntervalSince1970: 0))
        let lines = (0..<200).map { "line \($0)\n" }
        let bench = try await Bench(lines.joined(), now: { clock.withLock(\.self) })
        func write(_ isTheirs: (Int) -> Bool) async throws {
            let text = lines.enumerated().map { isTheirs($0) ? "theirs \($0)\n" : $1 }.joined()
            try bench.project.write(text, to: "a.txt")
            try await bench.wait { bench.shown == text }
        }

        try await write { $0 == 1 }
        clock.withLock { $0 += 599 }
        try await write { [1, 3].contains($0) }
        #expect(bench.document.offered.map(\.after) == ["theirs 1\n", "theirs 3\n"])
        clock.withLock { $0 += 2 }
        // Nothing goes from under the pointer by itself.
        #expect(bench.document.offered.count == 2)
        try await write { [1, 3, 5].contains($0) }
        #expect(bench.document.offered.map(\.after) == ["theirs 3\n", "theirs 5\n"])

        try await write { $0.isMultiple(of: 2) || [1, 3, 5].contains($0) }
        #expect(bench.document.hunks.count == 64 && bench.document.hunks.last?.after == "theirs 198\n")
        #expect(Set(bench.document.glow.lights.keys) == Set(bench.document.hunks.map(\.id)))
    }

    @Test("There is no way back in a file that can not be written, nor in a quick look", arguments: [false, true])
    func offersNothing(isPreview: Bool) async throws {
        let bench = try await Bench(isPreview: isPreview)
        if !isPreview { try bench.project.setPermissions(0o444, of: "a.txt") }
        try bench.project.write("ONE\n", to: "a.txt")
        if !isPreview { try bench.project.setPermissions(0o444, of: "a.txt") }
        try await bench.wait { bench.shown == "ONE\n" }
        if !isPreview { try await bench.wait { !bench.document.isWritable } }

        #expect(bench.document.offered.isEmpty && bench.document.glow.lights.count == 1)
        await bench.document.undo(try #require(bench.document.hunks.first).id)
        #expect(bench.shown == "ONE\n")
    }

    @Test("The caret tells which change is meant, and where it is in none it goes to the next")
    func undoesAtTheCaret() async throws {
        let bench   = try await Bench()
        let surface = StubSurface(bench.document.storage)
        bench.document.attach(surface)
        try bench.project.write("ONE\ntwo\nthree\nfour\nFIVE\n", to: "a.txt")
        try await bench.wait { bench.document.offered.count == 2 }

        surface.selection = NSRange(location: 6, length: 0)
        #expect(bench.document.activeHunk == nil)
        await bench.document.undoActiveHunk()
        #expect(bench.shown == "ONE\ntwo\nthree\nfour\nFIVE\n")
        #expect(bench.document.activeHunk?.after == "FIVE\n")
        await bench.document.undoActiveHunk()
        #expect(bench.shown == "ONE\ntwo\nthree\nfour\nfive\n")
        // From the last it goes on with the first.
        await bench.document.undoActiveHunk()
        #expect(bench.document.activeHunk?.after == "ONE\n")
    }

    @Test("Whatever both sides wrote, once all of the agent's is taken back the file is the person's")
    func undoesAtRandom() async throws {
        var chance = SeededGenerator(seed: 13)
        var undone = 0
        for round in 0..<300 {
            let bench = try await Bench(Self.dozen.joined(), quiet: 0)
            let mine  = edited("mine", &chance)
            try await bench.write(mine, edited("theirs", &chance))
            // They are in the way of nothing.
            let isAsked = !bench.document.conflicts.isEmpty
            if isAsked, Bool.random(using: &chance) { await bench.document.resolve(favoring: .local) }
            while let hunk = bench.document.offered.randomElement(using: &chance) {
                await bench.document.undo(hunk.id)
                undone += 1
            }
            await bench.document.resolve(favoring: .local)

            #expect(bench.shown == mine, "round \(round)")
            #expect(bench.disk == mine && bench.document.saveState == .saved && bench.document.hunks.isEmpty, "round \(round)")
        }
        #expect(undone > 300)
    }

    @Test("However many times an agent wrote over its own lines, all of it taken back is the text from before, in any order")
    func undoesLayersAtRandom() async throws {
        var chance = SeededGenerator(seed: 14)
        var undone = 0
        for round in 0..<250 {
            let bench = try await Bench(Self.dozen.joined(), quiet: 0)
            for turn in 0..<4 {
                var lines = bench.shown.split(separator: "\n").map { "\($0)\n" }
                for index in 0..<Int.random(in: 1...3, using: &chance) {
                    let place  = Int.random(in: 0..<lines.count, using: &chance)
                    let length = min(Int.random(in: 0...3, using: &chance), lines.count - place - 1)
                    let new    = (0..<Int.random(in: 0...2, using: &chance)).map { "theirs \(turn) \(index) \($0)\n" }
                    lines.replaceSubrange(place..<(place + length), with: new)
                }
                try bench.project.write(lines.joined(), to: "a.txt")
                await bench.document.save()
                #expect(bench.shown == lines.joined(), "round \(round)")
            }
            while let hunk = bench.document.offered.randomElement(using: &chance) {
                await bench.document.undo(hunk.id)
                undone += 1
            }

            #expect(bench.shown == Self.dozen.joined(), "round \(round)")
            #expect(bench.disk == bench.shown && bench.document.hunks.isEmpty && bench.document.glow.lights.isEmpty, "round \(round)")
        }
        #expect(undone > 1_000)
    }
}
