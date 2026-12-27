#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI
import Testing
@testable import CoCo

/// What there is to choose where a person and an agent changed the same lines, in the text itself.
@MainActor
@Suite("Conflict cards", .serialized, .timeLimit(.minutes(1)))
final class ConflictCardsTests: EditorBench {

    private typealias Card = NSHostingView<EditorConflictCard>

    /// As tall as a line is with the font the tests have.
    private static let line: CGFloat = 18

    /// Both sides changed each of these lines, counted from 1.
    private func conflicted(
        _ numbers: Int...,
        theirs   : String = "theirs",
        text     : String = EditorBench.lines,
        lookingAt first: Int = 1,
        in folder: ProjectFolder
    ) async throws -> (document: EditorDocument, surface: CodeEditorSurface) {
        let (document, surface) = try await editor(of: text, in: folder)
        document.activeAgent = { .claudeCode }
        place(surface)
        surface.reveal(line: first, column: 1)
        surface.takeKeyboard()
        var external = text
        for number in numbers {
            let words = "line \(number)\n"
            document.storage.replaceCharacters(in: document.storage.mutableString.range(of: words), with: "mine \(number)\n")
            external = external.replacing(words, with: "\(theirs) \(number)\n")
        }
        try folder.write(external, to: "Notes.swift")
        await document.save()
        try #require(document.conflicts.count == numbers.count)
        window.layoutIfNeeded()
        return (document, surface)
    }

    /// From the first to the last.
    private func cards(in surface: CodeEditorSurface) -> [Card] {
        func views(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
        return views(in: surface.view).compactMap { $0 as? Card }.sorted { place(of: $0, in: surface).minY < place(of: $1, in: surface).minY }
    }

    private func place(of card: Card, in surface: CodeEditorSurface) -> CGRect {
        surface.canvas.convert(card.bounds, from: card)
    }

    private func top(of line: Int, in surface: CodeEditorSurface) throws -> CGFloat {
        try #require(surface.frame(of: (line - 1)..<line)).minY
    }

    @Test("What only one side changed comes together without a word")
    func staysQuiet() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        place(surface)
        let place = try top(of: 9, in: surface)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 4), with: "mine")
        try folder.write(Self.lines.replacing("line 8\n", with: "theirs\n"), to: "Notes.swift")
        await document.save()
        window.layoutIfNeeded()

        #expect(document.storage.string == "mine" + Self.lines.replacing("line 8\n", with: "theirs\n").dropFirst(4))
        #expect(document.conflicts.isEmpty && document.problem == nil && EditorTabItem.Mark(document) == nil)
        #expect(try cards(in: surface).isEmpty && top(of: 9, in: surface) == place)
        #expect(document.lastAgentRanges == [7..<8])
    }

    @Test("A card stands between its lines and the next, over none of them, until a side is chosen", arguments: [
        EditorConflict.Side.local, .external,
    ])
    func takesRoom(side: EditorConflict.Side) async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await conflicted(3, 6, in: folder)
        let places = cards(in: surface).map { place(of: $0, in: surface) }
        try #require(places.count == 2)
        #expect(EditorTabItem.Mark(document) == .divided)

        #expect(places.allSatisfy { $0.minX == 0 && $0.width == surface.view.bounds.width && $0.height > 2 * Self.line })
        #expect(try top(of: 3, in: surface) == 2 * Self.line)
        #expect(places[0].minY == 3 * Self.line)
        #expect(try top(of: 4, in: surface) == places[0].maxY)
        #expect(places[1].minY == places[0].maxY + 3 * Self.line)
        #expect(try top(of: 7, in: surface) == places[1].maxY)
        #expect(surface.canvas.frame.height == 401 * Self.line + places[0].height + places[1].height)

        // Typing over it takes it along, and its text is laid out as it was.
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "new\n")
        window.layoutIfNeeded()
        #expect(cards(in: surface).map { place(of: $0, in: surface).minY } == places.map { $0.minY + Self.line })
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 4), with: "")

        cards(in: surface)[0].rootView.onChoose(side)
        try await wait { document.conflicts.count == 1 }
        window.layoutIfNeeded()
        #expect(cards(in: surface).map { place(of: $0, in: surface).minY } == [6 * Self.line])
        cards(in: surface)[0].rootView.onChoose(side)
        try await wait { document.saveState == .saved }
        window.layoutIfNeeded()
        #expect(cards(in: surface).isEmpty)
        #expect(try top(of: 7, in: surface) == 6 * Self.line)
        #expect(surface.canvas.frame.height == 401 * Self.line)
        let words = side == .local ? "mine" : "theirs"
        #expect(folder.text("Notes.swift") == Self.lines.replacing("line 3\n", with: "\(words) 3\n").replacing("line 6\n", with: "\(words) 6\n"))

        // What was typed is back at once.
        if side == .external {
            surface.canvas.undoManager?.undo()
            #expect(document.storage.string.contains("mine 6\n"))
        }
    }

    @Test("A card is under all the rows of a long line, and as wide as the text is")
    func followsWidth() async throws {
        let folder = try ProjectFolder()
        let long   = Self.words + "\n"
        let (document, surface) = try await editor(of: long + Self.lines, in: folder)
        let host = place(surface)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 4), with: "mine")
        try folder.write("theirs" + (long + Self.lines).dropFirst(4), to: "Notes.swift")
        await document.save()
        window.layoutIfNeeded()

        for width in [420, 260, 380] as [CGFloat] {
            host.frame.size.width = width
            window.layoutIfNeeded()
            let card = try #require(cards(in: surface).first)
            let rows = try top(of: 2, in: surface) - card.frame.height
            #expect(card.frame.width == width && rows.truncatingRemainder(dividingBy: Self.line) == 0 && rows > 2 * Self.line)
            #expect(place(of: card, in: surface).minY == rows)
        }

        // Another font has it be as tall as that needs.
        let height = try #require(cards(in: surface).first).frame.height
        var typography = EditorTypography.default
        typography.size = 18
        surface.show(EditorStyle(theme: .nord, appearance: .dark, typography: typography), isEditable: true)
        window.layoutIfNeeded()
        let card = try #require(cards(in: surface).first)
        #expect(card.frame.height > height && card.rootView.style.theme == .nord)
        #expect(try place(of: card, in: surface).maxY == top(of: 2, in: surface))
    }

    @Test("↑ and ↓ go past a card to the line on its other side, in the same column", arguments: [false, true])
    func passes(isSelecting: Bool) async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await conflicted(5, in: folder)
        let text   = document.storage.mutableString
        let first  = text.range(of: "mine 5").location + 3
        let second = text.range(of: "line 6").location + 3
        surface.select(NSRange(location: first, length: 0))
        let place = surface.canvas.visibleRect

        try press(.downArrow, isSelecting ? .shift : [])
        #expect(surface.selection == (isSelecting ? NSRange(location: first, length: second - first) : NSRange(location: second, length: 0)))
        try press(.upArrow, isSelecting ? .shift : [])
        #expect(surface.selection == NSRange(location: first, length: 0))
        try press(.upArrow)
        #expect(surface.selection == NSRange(location: text.range(of: "line 4").location + 3, length: 0))
        #expect(surface.canvas.visibleRect == place)
        #expect(cards(in: surface).count == 1)
    }

    @Test("The text stays in place under the pointer as it is scrolled past a card, wherever that came up", arguments: [1, 200, 390])
    func scrolls(lookingAt first: Int) async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await conflicted(100, 250, lookingAt: first, in: folder)
        let clip = try #require(surface.view as? NSScrollView).contentView
        for step in [37, -41] as [CGFloat] {
            while step > 0 ? clip.bounds.maxY < surface.canvas.frame.maxY - 50 : clip.bounds.minY > 50 {
                let sight = surface.canvas.visibleRect
                let line  = try #require((0..<400).first { try place(of: $0, in: surface) > 60 })
                let place = try place(of: line, in: surface)
                clip.scroll(to: CGPoint(x: 0, y: clip.bounds.minY + step))
                (surface.view as? NSScrollView)?.reflectScrolledClipView(clip)
                window.layoutIfNeeded()
                #expect(try abs(self.place(of: line, in: surface) - (place - step)) < 0.6, "line \(line + 1) at \(sight.minY)")
            }
        }
        for card in cards(in: surface) {
            let number = card.rootView.conflict.common == "line 100\n" ? 100 : 250
            #expect(try place(of: card, in: surface).maxY == top(of: number + 1, in: surface))
        }
        #expect(document.conflicts.count == 2)
    }

    @Test("What is in sight stays there as a card above it comes and goes")
    func staysUnmoved() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        let host   = place(surface)
        let scroll = try #require(surface.view as? NSScrollView)
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 40 * Self.line))
        scroll.reflectScrolledClipView(scroll.contentView)
        window.layoutIfNeeded()
        let before = try place(of: 45, in: surface)
        document.storage.replaceCharacters(in: document.storage.mutableString.range(of: "line 38\n"), with: "mine 38\n")
        try folder.write(Self.lines.replacing("line 38\n", with: "theirs 38\n"), to: "Notes.swift")
        await document.save()
        window.layoutIfNeeded()
        let height = try #require(cards(in: surface).first).frame.height
        #expect(try place(of: 45, in: surface) == before)

        // Its buttons are beside its words then.
        host.frame.size.width = 600
        window.layoutIfNeeded()
        #expect(try #require(cards(in: surface).first).frame.height < height)
        #expect(try place(of: 45, in: surface) == before)

        await document.resolve(favoring: .external)
        window.layoutIfNeeded()
        #expect(try cards(in: surface).isEmpty && place(of: 45, in: surface) == before)
    }

    @Test("However the text is edited, each card is under its own lines, and nothing else has room for one", arguments: 0..<6)
    func staysWithItsLines(seed: UInt64) async throws {
        var chance = SeededGenerator(seed: seed)
        let folder = try ProjectFolder()
        let (document, surface) = try await conflicted(3, 6, 8, 40, in: folder)
        let scroll = try #require(surface.view as? NSScrollView)
        for step in 0..<60 {
            let text   = document.storage.mutableString
            let sight  = try #require((surface.canvas as? TextView)?.visibleTextRange)
            let first  = text.lineRange(for: NSRange(location: Int.random(in: sight.location..<sight.upperBound, using: &chance), length: 0))
            let second = text.lineRange(for: NSRange(location: min(first.upperBound, text.length - 1), length: 0))
            let what   = Int.random(in: 0..<8, using: &chance)
            surface.select(NSRange(location: Int.random(in: first.location..<first.upperBound, using: &chance), length: 0))
            switch what {
            case 0, 1:
                surface.select(what == 0 ? first : first.union(second))
                surface.canvas.deleteBackward(nil)
            case 2: try press("\r", [])
            case 3: try press("/", .command)
            case 4: surface.canvas.undoManager?.undo()
            case 5: surface.canvas.undoManager?.redo()
            case 6:
                scroll.contentView.scroll(to: CGPoint(x: 0, y: CGFloat.random(in: 0..<900, using: &chance)))
                scroll.reflectScrolledClipView(scroll.contentView)
            default:
                guard step > 40, let conflict = document.conflicts.randomElement(using: &chance) else { break }
                await document.resolve(conflict.id, favoring: .random(using: &chance) ? .local : .external)
            }
            window.layoutIfNeeded()

            let cards = cards(in: surface)
            #expect(cards.count == document.conflicts.count)
            for line in 0..<100 {
                let frame = try #require(surface.frame(of: line..<(line + 1)))
                guard frame.intersects(surface.canvas.visibleRect) else { continue }

                var end = frame.minY + Self.line
                for conflict in document.conflicts {
                    let lines = document.lines(of: conflict.range)
                    guard max(lines.upperBound - 1, 0) == line else { continue }

                    let card = try #require(cards.first { $0.rootView.conflict.id == conflict.id })
                    #expect(place(of: card, in: surface).minY == end, "\(conflict.local) after \(what) in step \(step)")
                    end += card.frame.height
                }
                #expect(frame.maxY == end, "line \(line + 1) after \(what) in step \(step)")
            }
        }
    }

    @Test("Going to the next lines to choose between has their card in sight, and begins again after the last")
    func reveals() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await conflicted(100, 250, in: folder)
        for number in [100, 250, 100] {
            document.revealConflict()
            window.layoutIfNeeded()
            let text = document.storage.mutableString
            #expect(surface.selection == NSRange(location: text.range(of: "mine \(number)").location, length: 0))
            let card = try #require(cards(in: surface).first { $0.rootView.conflict.local == "mine \(number)\n" })
            #expect(surface.canvas.visibleRect.contains(place(of: card, in: surface)))
        }
    }

    @Test("The keyboard is back in the text as the button that had it is gone")
    func returnsKeyboard() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await conflicted(3, in: folder)
        let card = try #require(cards(in: surface).first)
        let button = NSButton()
        card.addSubview(button)
        try #require(window.makeFirstResponder(button))
        #expect(document.hasKeyboard)
        await document.resolve(favoring: .local)
        #expect(window.firstResponder === surface.canvas)
    }

    @Test("Everything may be gone here and changed there")
    func isUnderNothing() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "one\ntwo\n", in: folder)
        place(surface)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: document.storage.length), with: "")
        try folder.write("1\n2\n", to: "Notes.swift")
        await document.save()
        window.layoutIfNeeded()
        let card = try #require(cards(in: surface).first)
        #expect(place(of: card, in: surface).minY == Self.line)
        #expect(EditorConflictCard.words(for: card.rootView.conflict) == "Another app changed lines you deleted")

        card.rootView.onChoose(.external)
        try await wait { document.saveState == .saved }
        window.layoutIfNeeded()
        #expect(document.storage.string == "1\n2\n" && cards(in: surface).isEmpty)
    }

    @Test("Several cards stand one under the other once all of the text is gone")
    func shareNothing() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await conflicted(3, 6, in: folder)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: document.storage.length), with: "")
        window.layoutIfNeeded()
        let places = cards(in: surface).map { place(of: $0, in: surface) }
        try #require(places.count == 2)
        #expect(places[0].minY == Self.line && places[1].minY == places[0].maxY)
    }

    @Test("A bar in the color of the caret is before the lines, and the numbers stay")
    func marksLines() async throws {
        let folder  = try ProjectFolder()
        let (document, surface) = try await conflicted(3, in: folder)
        let numbers = try #require(surface.view.subviews.flatMap { [$0] + $0.subviews }.compactMap { $0 as? LineNumbers }.first)
        let part    = CGRect(x: 0, y: 0, width: numbers.bounds.width, height: 4 * Self.line)
        let image   = try #require(numbers.bitmapImageRepForCachingDisplay(in: part))
        numbers.cacheDisplay(in: part, to: image)
        let scale   = CGFloat(image.pixelsHigh) / part.height
        func isBarred(_ line: CGFloat) -> Bool {
            let color = image.colorAt(x: Int((LineNumbers.barPlace + 1.5) * scale), y: Int((line - 0.5) * Self.line * scale))
            return (color?.alphaComponent ?? 0) > 0.9
        }
        #expect([1, 2, 3].map(isBarred) == [false, false, true] && document.conflicts.count == 1)
        #expect(numbers.barColor == NSColor(EditorThemeMapper.palette(for: .graphite, appearance: .light).caret))
    }

    @Test("It is said in a few words who did what, and what there is to accept", arguments: [
        (("a\n", "b\n", "c\n"), ModelProvider?.some(.claudeCode), "Claude changed this line too"),
        (("a\nb\n", "b\n", "c\n"), .codex, "Codex changed these lines too"),
        (("a", "b", "c"), nil, "Another app changed this line too"),
        (("", "b\n", "c\n"), .claudeCode, "Claude wrote something here too"),
        (("a\n", "", "c\n"), .claudeCode, "Claude changed a line you deleted"),
        (("a\nb\n", "", "c\n"), .claudeCode, "Claude changed lines you deleted"),
        (("a\n", "b\n", ""), .claudeCode, "Claude deleted this line"),
        (("a\nb\n", "b\n", ""), nil, "Another app deleted these lines"),
    ])
    func says(sides: (common: String, local: String, external: String), provider: ModelProvider?, words: String) {
        let conflict = LineMerge.Conflict(
            mergedLines: 0..<1,
            mergedRange: NSRange(location: 0, length: 1),
            baseRange  : NSRange(location: 0, length: 1),
            common     : sides.common,
            local      : sides.local,
            external   : sides.external
        )
        #expect(EditorConflictCard.words(for: EditorConflict(conflict, id: UUID(), provider: provider)) == words)
        #expect(EditorConflictCard.acceptTitle(for: provider) == (provider == nil ? "Accept External" : "Accept Agent"))
    }
}
#endif
