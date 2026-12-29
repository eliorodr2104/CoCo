#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI
import Testing
@testable import CoCo

/// What an agent wrote, in the text itself: the way back from each change, and the light around it.
@MainActor
@Suite("Hunk cards", .serialized, .timeLimit(.minutes(1)))
final class HunkCardsTests: EditorBench {

    private typealias Card = NSHostingView<EditorHunkCard>

    /// As tall as a line is with the font the tests have.
    private static let line: CGFloat = 18

    /// Has an agent write the file, and lays out what comes of it.
    private func write(_ text: String, to document: EditorDocument, in folder: ProjectFolder) async throws {
        document.activeAgent = { .claudeCode }
        try folder.write(text, to: "Notes.swift")
        await document.save()
        await settle()
    }

    /// Lays all of it out. Of many cards only a few are made at a time.
    private func settle() async {
        for _ in 0..<10 {
            window.layoutIfNeeded()
            await Task.yield()
        }
    }

    private func cards(in surface: CodeEditorSurface) -> [Card] { views(Card.self, in: surface) }

    @Test("Under what an agent wrote is a row with the way back, over none of the lines, until it is used or sent away", arguments: [false, true])
    func takesRoom(isKept: Bool) async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        place(surface)
        let text = Self.lines.replacing("line 3\n", with: "theirs 3\nand more\n").replacing("line 6\n", with: "")
        try await write(text, to: document, in: folder)

        let places = cards(in: surface).map { place(of: $0, in: surface) }
        try #require(places.count == 2)
        #expect(places.allSatisfy { $0.minX == 0 && $0.width == surface.view.bounds.width && $0.height == EditorHunkCard.height })
        #expect(try places[0].minY == 4 * Self.line && top(of: 5, in: surface) == places[0].maxY)
        // Lines that are gone have theirs where they were.
        #expect(try places[1].minY == places[0].maxY + 2 * Self.line && top(of: 7, in: surface) == places[1].maxY)
        #expect(cards(in: surface).map { EditorHunkCard.words(for: $0.rootView.hunk) } == ["Claude changed 2 lines", "Claude deleted a line"])

        let card = try #require(cards(in: surface).first).rootView
        if isKept { card.onKeep() } else { card.onUndo() }
        try await wait { document.offered.count == 1 && document.saveState == .saved }
        window.layoutIfNeeded()
        #expect(document.storage.string == (isKept ? text : Self.lines.replacing("line 6\n", with: "")))
        #expect(folder.text("Notes.swift") == document.storage.string)
        let under = CGFloat(isKept ? 6 : 5) * Self.line
        #expect(cards(in: surface).map { place(of: $0, in: surface).minY } == [under])

        // It is an edit like any other, and all of it is back in one step.
        surface.canvas.undoManager?.undo()
        window.layoutIfNeeded()
        #expect(document.storage.string == (isKept ? Self.lines : text))
    }

    @Test("What is selected, what is in sight and the keyboard stay as a change somewhere else is taken back")
    func leavesTheRestAlone() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        place(surface)
        surface.reveal(line: 100, column: 1)
        surface.takeKeyboard()
        window.layoutIfNeeded()
        try await write(Self.lines.replacing("line 3\n", with: "theirs\nof\nfour\nlines\n"), to: document, in: folder)
        let words = document.storage.mutableString.range(of: "line 101\nline 102")
        surface.select(words)
        window.layoutIfNeeded()
        let number = try #require(surface.line(at: words.location))
        let before = try place(of: number, in: surface)

        await document.undo(try #require(document.offered.first).id)
        window.layoutIfNeeded()
        #expect(document.storage.string == Self.lines)
        #expect(document.storage.mutableString.substring(with: surface.selection) == "line 101\nline 102")
        #expect(try place(of: number - 3, in: surface) == before)
        #expect(window.firstResponder === surface.canvas)

        // What is typed goes on there.
        surface.canvas.insertText("typed")
        #expect(document.storage.string == Self.lines.replacing("line 101\nline 102", with: "typed"))
    }

    @Test("A file that was written anew has rows only where the person looks, each under its own lines")
    func makesWhatIsSeen() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        place(surface)
        let theirs = (1...400).map { $0.isMultiple(of: 3) ? "theirs \($0)\n" : "line \($0)\n" }.joined()
        try await write(theirs, to: document, in: folder)
        #expect(document.offered.count == 64 && cards(in: surface).isEmpty)

        let scroll = try #require(surface.view as? NSScrollView)
        for line in [215, 300, 398, 230] {
            surface.reveal(line: line, column: 1)
            scroll.reflectScrolledClipView(scroll.contentView)
            await settle()
            let seen = cards(in: surface).filter { place(of: $0, in: surface).intersects(surface.canvas.visibleRect) }
            #expect(!seen.isEmpty)
            for card in seen {
                let own = try #require(document.offered.first { $0.id == card.rootView.hunk.id })
                let end = document.lines(of: own.range).upperBound
                #expect(try place(of: card, in: surface).maxY == top(of: end + 1, in: surface), "line \(end)")
            }
        }
        #expect(cards(in: surface).count < 60)
    }

    @Test("Of many that come into sight a few are made at a time, and the lines have room for all of them from the start")
    func makesAFewAtATime() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        place(surface)
        try await write((1...400).map { $0.isMultiple(of: 2) ? "theirs \($0)\n" : "line \($0)\n" }.joined(), to: document, in: folder)
        func places() throws -> [CGFloat] { try (345..<355).map { try place(of: $0, in: surface) } }

        surface.reveal(line: 350, column: 1)
        window.layoutIfNeeded()
        let few    = cards(in: surface).count
        let before = try places()
        await settle()
        #expect(few > 0 && few < cards(in: surface).count)
        #expect(try places() == before)
    }

    @Test("However the text is edited, each row is under its own lines, and nothing else has room for one", arguments: 0..<6)
    func staysWithItsLines(seed: UInt64) async throws {
        var chance = SeededGenerator(seed: seed)
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        place(surface)
        surface.takeKeyboard()
        var count = 0
        for step in 0..<50 {
            let text  = document.storage.mutableString
            let sight = try #require((surface.canvas as? TextView)?.visibleTextRange)
            let first = text.lineRange(for: NSRange(location: Int.random(in: sight.location..<sight.upperBound, using: &chance), length: 0))
            surface.select(NSRange(location: Int.random(in: first.location..<first.upperBound, using: &chance), length: 0))
            switch Int.random(in: 0..<8, using: &chance) {
            case 0:
                surface.select(first)
                surface.canvas.deleteBackward(nil)
            case 1: try press("\r", [])
            case 2: surface.canvas.undoManager?.undo()
            case 3: surface.canvas.undoManager?.redo()
            case 4, 5:
                // The person's own line may be among them, and is to be chosen for then.
                var lines = (folder.text("Notes.swift") ?? "").split(separator: "\n", omittingEmptySubsequences: false).map { "\($0)\n" }
                let place = Int.random(in: 0..<12, using: &chance)
                lines.replaceSubrange(place..<(place + Int.random(in: 0...2, using: &chance)), with: Bool.random(using: &chance) ? ["theirs \(step)\n"] : [])
                try folder.write(String(lines.joined().dropLast()), to: "Notes.swift")
                await document.save()
            case 6:
                if let hunk = document.offered.randomElement(using: &chance) { await document.undo(hunk.id) }
            default:
                if let conflict = document.conflicts.randomElement(using: &chance) {
                    await document.resolve(conflict.id, favoring: .random(using: &chance) ? .local : .external)
                } else if let hunk = document.offered.randomElement(using: &chance) {
                    document.keep(hunk.id)
                }
            }
            await settle()

            let views = Dictionary(uniqueKeysWithValues: cards(in: surface).map { ($0.rootView.hunk.id, $0 as NSView) }
                + views(NSHostingView<EditorConflictCard>.self, in: surface).map { ($0.rootView.conflict.id, $0 as NSView) })
            let known = document.conflicts.map { ($0.id, $0.range) } + document.offered.map { ($0.id, $0.range) }
            count += document.offered.count
            for line in 0..<40 {
                guard let frame = surface.frame(of: line..<(line + 1)), frame.intersects(surface.canvas.visibleRect) else { continue }

                var end = frame.minY + Self.line
                for (id, range) in known where line == max(document.lines(of: NSRange(location: max(range.upperBound - 1, 0), length: 0)).lowerBound, 0) {
                    // Only what is out of sight has none yet.
                    guard let card = views[id] else {
                        #expect(end >= surface.canvas.visibleRect.maxY, "step \(step)")
                        end += EditorHunkCard.height
                        continue
                    }
                    #expect(self.place(of: card, in: surface).minY == end, "line \(line + 1) in step \(step)")
                    end += card.frame.height
                }
                #expect(frame.maxY == end, "line \(line + 1) in step \(step)")
            }
        }
        #expect(count > 10)
    }

    @Test("Going to another tab and back finds the text and what is under its lines where they were")
    func comesBack() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        let host = place(surface)
        surface.reveal(line: 60, column: 1)
        document.storage.replaceCharacters(in: document.storage.mutableString.range(of: "line 58\n"), with: "mine\n")
        let theirs = Self.lines.replacing("line 40\n", with: "theirs 40\n").replacing("line 58\n", with: "theirs\n").replacing("line 62\n", with: "theirs 62\n")
        try await write(theirs, to: document, in: folder)
        func places() throws -> [CGFloat] {
            try (50..<66).map { try place(of: $0, in: surface) }
                + cards(in: surface).map { place(of: $0, in: surface).minY - surface.canvas.visibleRect.minY }.filter { $0 > 0 }
        }
        let before = try places()
        #expect(document.conflicts.count == 1 && document.offered.count == 2)

        host.removeFromSuperview()
        place(surface)
        #expect(try places() == before)
    }

    // MARK: The light

    /// Time that goes on when it is told to.
    private final class Clock {

        private(set) var sleepers: [CheckedContinuation<Void, Never>] = []

        func sleep() async { await withCheckedContinuation { sleepers.append($0) } }

        func pass() {
            let due = sleepers
            sleepers = []
            for sleeper in due { sleeper.resume() }
        }
    }

    /// What is behind the code of each, the line around it being before that.
    private func lights(in surface: CodeEditorSurface) -> [CALayer] {
        let layers = surface.canvas.layer?.sublayers ?? []
        let fills  = layers.filter { $0 is CAGradientLayer && $0.zPosition < 0 }
        let lines  = layers.filter { $0.sublayers?.contains { $0 is CAGradientLayer } == true && $0.zPosition > 0 }
        #expect(Set(fills.map { "\($0.frame) \($0.opacity)" }) == Set(lines.map { "\($0.frame) \($0.opacity)" }) && fills.count == lines.count)
        return fills.sorted { $0.frame.minY < $1.frame.minY }
    }

    @Test("A light is under the code an agent wrote, around its lines alone, and nothing is left of it once it went out")
    func shines() async throws {
        let clock  = Clock()
        let folder = try ProjectFolder()
        let glow   = HunkGlow(sleep: { _ in await clock.sleep() }, reducesMotion: { false })
        let (document, surface) = try await editor(of: Self.lines, in: folder, glow: glow)
        place(surface)
        #expect(lights(in: surface).isEmpty && glow.isIdle)
        let text = Self.lines.replacing("line 3\n", with: "theirs 3\nand more\n").replacing("line 8\n", with: "theirs 8\n").replacing("line 12\n", with: "")
        try await write(text, to: document, in: folder)

        let shown = lights(in: surface)
        // Where lines are gone there is nothing to shine.
        try #require(shown.count == 2)
        #expect(shown[0].frame.minY == 2 * Self.line && shown[0].frame.height == 2 * Self.line)
        #expect(try shown[1].frame.minY == top(of: 9, in: surface) && shown[1].frame.height == Self.line)
        #expect(shown.allSatisfy { $0.frame.minX > 0 && $0.frame.maxX < surface.canvas.bounds.maxX })
        // They go along with their lines.
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "new\n")
        window.layoutIfNeeded()
        #expect(lights(in: surface).map(\.frame.minY) == shown.map(\.frame.minY) && shown[0].frame.minY == 3 * Self.line)

        // An agent that goes back to a line of its own has it in the light of the others, not in one more.
        try await write("new\n" + text.replacing("and more\n", with: "and more again\n"), to: document, in: folder)
        #expect(glow.lights.count == 4 && lights(in: surface).count == 2)

        // Each of the two times it wrote goes out by itself.
        try await wait { clock.sleepers.count == 2 }
        clock.pass()
        try await wait { clock.sleepers.count == 2 }
        window.layoutIfNeeded()
        #expect(lights(in: surface).allSatisfy { $0.opacity == 0 && $0.animation(forKey: "fade") != nil } && !glow.isIdle)
        clock.pass()
        try await wait { glow.isIdle }
        window.layoutIfNeeded()
        #expect(lights(in: surface).isEmpty && glow.lights.isEmpty && glow.isIdle)
        // What can be taken back is so still.
        #expect(document.offered.count == 4 && !cards(in: surface).isEmpty)
    }

    @Test("What is written while another tab is looked at shines once the person comes back to it")
    func shinesWhenSeen() async throws {
        let clock  = Clock()
        let folder = try ProjectFolder()
        let glow   = HunkGlow(sleep: { _ in await clock.sleep() }, reducesMotion: { false })
        let (document, surface) = try await editor(of: Self.lines, in: folder, glow: glow)
        let host = place(surface)
        host.removeFromSuperview()
        try await write(Self.lines.replacing("line 3\n", with: "theirs\n"), to: document, in: folder)
        for _ in 0..<10 { await Task.yield() }
        #expect(glow.lights.count == 1 && glow.isIdle && clock.sleepers.isEmpty)

        place(surface)
        try await wait { clock.sleepers.count == 1 }
        #expect(lights(in: surface).count == 1)
        clock.pass()
        try await wait { clock.sleepers.count == 1 }
        clock.pass()
        try await wait { glow.isIdle }
    }

    @Test("What was done is said in a few words", arguments: [
        ("", "a\n", ModelProvider?.some(.codex), "Codex added this line"),
        ("", "a\nb\n", .some(.claudeCode), "Claude added 2 lines"),
        ("a\n", "b\n", nil, "Another app changed this line"),
        ("a\nb\nc\n", "b\nd\n", nil, "Another app changed 2 lines"),
        ("a\n", "", .some(.codex), "Codex deleted a line"),
        ("a\nb\n", "", nil, "Another app deleted 2 lines"),
    ])
    func says(before: String, after: String, provider: ModelProvider?, words: String) {
        let hunk = EditorHunk(
            id       : UUID(),
            provider : provider,
            range    : NSRange(location: 0, length: 0),
            before   : before,
            after    : after,
            appliedAt: Date()
        )
        #expect(EditorHunkCard.words(for: hunk) == words)
    }
}
#endif
