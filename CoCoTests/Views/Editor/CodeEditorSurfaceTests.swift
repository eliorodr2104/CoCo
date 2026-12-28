#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Code editor surface", .serialized, .timeLimit(.minutes(1)))
final class CodeEditorSurfaceTests: EditorBench {

    /// Has the keyboard, as a message or a terminal beside the editor does.
    private final class Neighbor: NSView {

        override var acceptsFirstResponder: Bool { true }

        override func keyDown(with event: NSEvent) {}
    }

    // MARK: Rows

    @Test("Every row of a long line ends in its place, and is found where it is drawn")
    func rows() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: Self.words + "\nlast\n", in: folder).surface
        place(surface)
        let canvas  = surface.canvas
        let text    = Self.words as NSString
        let line    = try #require(surface.frame(of: 0..<1))
        let height  = try #require(surface.frame(of: 1..<2)).height
        let count   = Int((line.height / height).rounded())
        #expect(count > 4)

        var next = 0
        for row in 0..<count {
            let y     = line.minY + (CGFloat(row) + 0.5) * height
            let start = canvas.accessibilityRange(for: CGPoint(x: canvas.accessibilityFrame(for: NSRange(location: 0, length: 1)).minX, y: y)).location
            let end   = canvas.accessibilityRange(for: CGPoint(x: canvas.bounds.maxX - 1, y: y)).location
            // Its last character is the space it was broken at, or the last one of the line.
            #expect(start == next)
            #expect(row == count - 1 ? end == text.length : text.character(at: end) == 0x20)
            next = end + 1

            // What is found in it is marked where a click finds it.
            let word  = text.range(of: "word", range: NSRange(location: start + 6, length: text.length - start - 6))
            guard word.location < end else { continue }

            let frame = canvas.accessibilityFrame(for: word)
            #expect(abs(frame.midY - y) < 1)
            #expect(canvas.accessibilityRange(for: CGPoint(x: frame.minX + 1, y: y)).location == word.location)
            #expect(canvas.accessibilityRange(for: CGPoint(x: frame.maxX - 1, y: y)).location == word.location + word.length)
        }
        #expect(canvas.subviews.allSatisfy { $0.frame.maxX <= canvas.bounds.maxX })
    }

    @Test("Code beside the chat keeps its lines whole, and words do not", arguments: [
        ("Notes.swift", true, 1), ("Notes.md", true, 2), ("Notes.txt", true, 2), ("Notes.swift", false, 2),
    ])
    func wraps(name: String, isPreview: Bool, atLeast rows: Int) async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: Self.words + "\nlast\n", named: name, in: folder, isPreview: isPreview).surface
        place(surface)
        let height  = try #require(surface.frame(of: 1..<2)).height
        let count   = Int((try #require(surface.frame(of: 0..<1)).height / height).rounded())
        #expect(rows == 1 ? count == 1 : count >= rows)
    }

    @Test("The text stays under the pointer as it is scrolled up to long lines nobody has seen", arguments: [13, 41, 120])
    func scrollsUp(by step: CGFloat) async throws {
        let folder = try ProjectFolder()
        let text   = (0..<200).map { String(repeating: "word ", count: 5 + $0 * 7 % 60) + "\n" }.joined()
        let surface = try await editor(of: text, named: "Notes.md", in: folder).surface
        place(surface)
        surface.reveal(line: 190, column: 1)
        let scroll = try #require(surface.view as? NSScrollView)
        while scroll.contentView.bounds.minY > step {
            let line  = try #require((0..<200).first { try place(of: $0, in: surface) > 0 })
            let place = try place(of: line, in: surface)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: scroll.contentView.bounds.minY - step))
            scroll.reflectScrolledClipView(scroll.contentView)
            window.layoutIfNeeded()
            #expect(try abs(self.place(of: line, in: surface) - (place + step)) < 0.6, "line \(line + 1)")
        }
    }

    /// The text view adds up the heights of the lines. With a little lost in that, it would not find the first line at the top,
    /// and lay out none after it.
    @Test("The lines in sight have their words, however many come and go above them", arguments: [3, 14, 15])
    func keepsItsLines(seed: UInt64) async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: Self.lines, in: folder).surface
        place(surface)
        let canvas  = try #require(surface.canvas as? CodeTextView)
        var chance  = SeededGenerator(seed: seed)
        for turn in 0..<150 {
            let line = try #require(canvas.layoutManager.textLineForIndex(Int.random(in: 0..<4, using: &chance))).range
            let edit = Bool.random(using: &chance)
                ? TextEdit(range: line, text: "")
                : TextEdit(range: NSRange(location: line.location, length: 0), text: "one\n🚀 two\n" + Self.words + "\n")
            surface.apply([edit])
            window.layoutIfNeeded()
            let made = Array(canvas.madeLines).map(\.data.lineFragments.count)
            try #require(made.count > 3 && made.allSatisfy { $0 > 0 }, "turn \(turn)")
            #expect(canvas.layoutManager.textLineForIndex(0)?.yPos == 0)
        }
    }

    @Test("Nothing is shown beyond the end, neither as that is gone to nor as the text gets shorter")
    func staysInTheText() async throws {
        let folder = try ProjectFolder()
        let long   = Array(repeating: Self.words, count: 10).joined(separator: " ") + "\n"
        let (document, surface) = try await editor(of: long + "last", in: folder)
        place(surface)
        let clip   = try #require(surface.view as? NSScrollView).contentView
        surface.select(NSRange(location: document.storage.length, length: 0))
        #expect(clip.bounds.minY > 400 && clip.bounds == clip.constrainBoundsRect(clip.bounds))

        surface.apply([TextEdit(range: NSRange(location: 0, length: long.utf16.count), text: "")])
        window.layoutIfNeeded()
        #expect(try place(of: 0, in: surface) == 0)
    }

    // MARK: Edits from outside

    @Test("What others wrote leaves the caret on its words and the text in sight where it is, and is taken back in one step")
    func applies() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        place(surface)
        surface.reveal(line: 200, column: 3)
        let caret = surface.selection
        let place = try place(of: 199, in: surface)
        #expect(surface.canvas.visibleRect.height > place && place > 0)

        let above = "one\ntwo\nthree\n"
        let gone  = (Self.lines as NSString).range(of: "line 300\n")
        surface.apply([
            TextEdit(range: NSRange(location: 0, length: 0), text: above),
            TextEdit(range: gone, text: ""),
        ])
        let changed = above + Self.lines.replacing("line 300\n", with: "")
        #expect(document.storage.string == changed)
        #expect(surface.selection == NSRange(location: caret.location + above.utf16.count, length: 0))
        #expect(document.activeLines == 202..<203)
        #expect(try abs(self.place(of: 202, in: surface) - place) < 1)

        // Typed after it, which is a step of its own.
        window.makeFirstResponder(surface.canvas)
        window.sendEvent(try key("x", code: 7))
        #expect(document.storage.string != changed)
        surface.canvas.undoManager?.undo()
        #expect(document.storage.string == changed)
        surface.canvas.undoManager?.undo()
        #expect(document.storage.string == Self.lines)
    }

    @Test("What others wrote in the lines the caret is on selects none of them, and the next letter is only added")
    func keepsTheCaretACaret() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "let a = 1\nlet total = a + b\nlet c = 3\n", in: folder)
        place(surface)
        surface.takeKeyboard()
        surface.reveal(line: 2, column: 18)
        try folder.write("let a = 1\nlet total: Int = a + b\nlet c = 3\n", to: "Notes.swift")
        try await wait { document.storage.string.contains("Int") }
        #expect(surface.selection.length == 0)
        window.sendEvent(try key(".", code: 47))
        #expect(document.storage.string == "let a = 1\nlet total: Int = a + b.\nlet c = 3\n")
    }

    @Test("All of the lines may be written anew at once, and those in sight are still the ones there")
    func staysAsAllIsMovedIn() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        place(surface)
        surface.reveal(line: 200, column: 3)
        let place = try place(of: 199, in: surface)
        surface.apply([TextEdit(
            range: NSRange(location: 0, length: Self.lines.utf16.count),
            text : Self.lines.replacing("line", with: "    line")
        )])
        #expect(try abs(self.place(of: 199, in: surface) - place) < 1)
        #expect(surface.selection == NSRange(location: document.storage.mutableString.range(of: "line 200\n").location + 2, length: 0))
    }

    @Test("Typing goes to the file a moment later, with the colors no part of it")
    func types() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "let a = 1\n", in: folder)
        place(surface)
        surface.takeKeyboard()
        #expect(document.hasKeyboard && document.saveState == .saved)
        window.sendEvent(try key("x", code: 7))
        #expect(document.saveState == .edited)
        try await wait { folder.text("Notes.swift") == "xlet a = 1\n" }
        try await wait { document.saveState == .saved }
    }

    @Test("An accent that waits for its letter gets it in the right place, whatever others wrote before it")
    func composes() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "one\ntwo\nthree\n", in: folder)
        place(surface)
        surface.takeKeyboard()
        surface.reveal(line: 3, column: 1)
        let input   = try #require(surface.canvas as? any NSTextInputClient)
        let atCaret = NSRange(location: NSNotFound, length: 0)
        input.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: atCaret)
        #expect(surface.isComposing && document.storage.string == "one\ntwo\n´three\n")

        try folder.write("two\nthree\n", to: "Notes.swift")
        try await Task.sleep(for: .milliseconds(900))
        input.insertText("é", replacementRange: atCaret)
        try await wait { document.saveState == .saved }
        #expect(!surface.isComposing && document.storage.string == "two\néthree\n")
        #expect(folder.text("Notes.swift") == "two\néthree\n")
    }

    /// Begins an accent before "three", in the last of three lines.
    private func compose(in surface: CodeEditorSurface) throws {
        surface.takeKeyboard()
        surface.reveal(line: 3, column: 1)
        let input = try #require(surface.canvas as? any NSTextInputClient)
        input.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(surface.isComposing)
    }

    @Test("An accent that is left without its letter stays, and nothing waits for it any longer")
    func leavesAWord() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "one\ntwo\nthree\n", in: folder)
        let neighbor = Neighbor(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        place(surface, beside: neighbor)
        try compose(in: surface)

        window.makeFirstResponder(neighbor)
        #expect(!surface.isComposing)
        try folder.write("two\nthree\n", to: "Notes.swift")
        try await wait { document.storage.string == "two\n´three\n" }
        try await wait { folder.text("Notes.swift") == "two\n´three\n" }

        // What is typed after that goes where the caret is.
        surface.takeKeyboard()
        let input = try #require(surface.canvas as? any NSTextInputClient)
        input.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(document.storage.string == "two\n´xthree\n")
    }

    @Test("A click elsewhere in the text leaves the word that was being composed", arguments: [1, 2, 3])
    func clicksAway(clicks: Int) async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "one\ntwo\nthree\n", in: folder)
        place(surface)
        try compose(in: surface)

        let line = try #require(surface.frame(of: 2..<3))
        try click(at: CGPoint(x: line.maxX - 20, y: line.midY), times: clicks, in: surface)
        #expect(document.storage.string == "one\ntwo\n´three\n" && !surface.isComposing)
        // It went to the text all the same: to the end of the line, or to the word there, or to the line.
        #expect(surface.selection == [NSRange(location: 14, length: 0), NSRange(location: 9, length: 5), NSRange(location: 8, length: 7)][clicks - 1])
    }

    // MARK: Going to a line

    @Test("A line that is asked for before there is a place to show it in is in sight once there is one")
    func revealsLater() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        document.reveal(line: 300, column: 6)
        #expect(document.activeLines == 0..<1)
        place(surface)
        #expect(surface.selection == NSRange(location: (Self.lines as NSString).range(of: "line 300\n").location + 5, length: 0))
        let line = try #require(surface.frame(of: 299..<300))
        #expect(surface.canvas.visibleRect.minY <= line.minY && line.maxY <= surface.canvas.visibleRect.maxY)

        // Past the end it is the last line, and not another.
        document.reveal(line: 9_999, column: 9_999)
        #expect(document.activeLines == 400..<401)
    }

    // MARK: Only to be looked at

    @Test("A file that is only looked at has its line selected, takes no typing, and hands Esc on")
    func previews() async throws {
        let folder  = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder, isPreview: true)
        document.reveal(line: 30)
        var escapes = 0
        place(surface) { escapes += 1 }
        surface.takeKeyboard()
        #expect(window.firstResponder === surface.canvas)
        #expect((Self.lines as NSString).substring(with: surface.selection) == "line 30")

        window.sendEvent(try key("x", code: 7))
        #expect(document.storage.string == Self.lines)
        window.sendEvent(try escape())
        #expect(escapes == 1)

        // It follows the file all the same.
        surface.apply([TextEdit(range: NSRange(location: 0, length: 6), text: "First")])
        #expect(document.storage.string.hasPrefix("First\nline 2\n"))
        #expect((document.storage.string as NSString).substring(with: surface.selection) == "line 30")
    }

    @Test("A double click in a file that is only looked at selects the word there, also with its line selected")
    func selectsAWord() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: "one two three\n", in: folder, isPreview: true).surface
        surface.reveal(line: 1, column: nil)
        place(surface)
        #expect(surface.selection == NSRange(location: 0, length: 13))
        let word  = surface.canvas.accessibilityFrame(for: NSRange(location: 4, length: 3))
        try click(at: CGPoint(x: word.midX, y: word.midY), times: 2, in: surface)
        #expect(surface.selection == NSRange(location: 4, length: 3))
    }

    // MARK: Typing

    @Test("Return, Tab, ⌫ and brackets help with code, each in one step to undo", arguments: [
        ("a.swift", "if a {|", "\r", "if a {\n    |"),
        ("a.swift", "if a {|}\n", "\r", "if a {\n    |\n}\n"),
        ("a.swift", "a  |", "\r", "a  \n|"),
        ("a.swift", "{\n    |", "\r", "{\n\n    |"),
        ("a.py", "if a:|", "\u{3}", "if a:\n    |"),
        ("a.swift", "a|", "\t", "a   |"),
        ("a.swift", "a‹bc›d", "\t", "a   |d"),
        ("a.swift", "a\n        |", "\u{7f}", "a\n    |"),
        ("a.swift", "f(|)", "\u{7f}", "f|"),
        ("a.swift", "f|", "(", "f(|)"),
        ("a.swift", "‹a›", "{", "{‹a›}"),
        ("a.swift", "f(|)", ")", "f()|"),
        // What is only typed is not for CoCo to do, and words have no brackets to be closed.
        ("a.swift", "a|", "b", "a|"),
        ("a.md", "a|", "(", "a|"),
        ("a.txt", "a|", "[", "a|"),
        ("a.md", "- a|", "\r", "- a\n|"),
    ])
    func helps(name: String, before: String, key: String, after: String) async throws {
        let folder = try ProjectFolder()
        let (before, after) = (MarkedPage(before), MarkedPage(after))
        let (document, surface) = try await editor(of: before.text, named: name, in: folder)
        place(surface)
        surface.takeKeyboard()
        surface.select(before.selections[0])
        try press(key, [])
        #expect(document.storage.string == after.text && surface.selection == after.selections[0])
        guard before != after else { return }

        surface.canvas.undoManager?.undo()
        #expect(document.storage.string == before.text)
        #expect(surface.canvas.undoManager?.canUndo == false)
    }

    @Test("⌥ takes words by whole characters, where the text view cuts an emoji in two")
    func crossesWords() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "one 🚀.\n", in: folder)
        let end    = NSRange(location: 7, length: 0)
        place(surface)
        surface.takeKeyboard()
        try press(.rightArrow, .option)
        #expect(surface.selection == NSRange(location: 3, length: 0))
        try press(.rightArrow, .option)
        #expect(surface.selection == NSRange(location: 8, length: 0))
        try press(.leftArrow, .option)
        #expect(surface.selection == NSRange(location: 0, length: 0))

        surface.select(NSRange(location: 3, length: 0))
        try press(.deleteForward, .option)
        #expect(document.storage.string == "one")
        surface.canvas.undoManager?.undo()
        surface.select(end)
        try press(.delete, .option)
        #expect(document.storage.string == "\n")
        surface.canvas.undoManager?.undo()
        // What is selected is all that goes.
        surface.select(NSRange(location: 4, length: 2))
        try press(.delete, .option)
        #expect(document.storage.string == "one .\n")
    }

    @Test("Selecting begins at the caret, wherever that was before something was typed or left")
    func selectsFromTheCaret() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: "one\ntwo\nthree\n", in: folder).surface
        let canvas  = try #require(surface.canvas as? TextView)
        place(surface)
        surface.takeKeyboard()
        surface.select(NSRange(location: 7, length: 0))
        try press(.leftArrow)
        canvas.moveLeft(nil)
        canvas.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        try press(.leftArrow, .shift)
        canvas.moveLeftAndModifySelection(nil)
        #expect(surface.selection == NSRange(location: 6, length: 1))

        // ← goes to the start of what is selected, and the text view goes on from its end.
        try press(.upArrow, .shift)
        canvas.moveUpAndModifySelection(nil)
        try press(.leftArrow)
        canvas.moveLeft(nil)
        let caret = surface.selection.location
        #expect(surface.selection.length == 0 && caret < 4)
        try press(.rightArrow, .shift)
        canvas.moveRightAndModifySelection(nil)
        #expect(surface.selection == NSRange(location: caret, length: 1))
    }

    @Test("Several carets write over what is selected at each, in one step to undo, and are one where they meet")
    func writesInSeveralPlaces() async throws {
        let folder  = try ProjectFolder()
        let text    = "long 1\nlong 2\nlong 3\n"
        let (document, surface) = try await editor(of: text, in: folder)
        let canvas  = try #require(surface.canvas as? TextView)
        let atCaret = NSRange(location: NSNotFound, length: 0)
        place(surface)
        surface.takeKeyboard()
        canvas.selectionManager.setSelectedRanges([0, 7, 14].map { NSRange(location: $0, length: 4) })
        for letter in ["o", "k"] {
            try press(letter, [])
            canvas.insertText(letter, replacementRange: atCaret)
        }
        // The text view has the others behind the text by then, and ends the app at the next letter.
        #expect(document.storage.string == "ok 1\nok 2\nok 3\n")
        #expect(canvas.selectionManager.textSelections.map(\.range.location) == [2, 7, 12])
        canvas.undoManager?.undo()
        canvas.undoManager?.undo()
        #expect(document.storage.string == text)

        canvas.selectionManager.setSelectedRanges([0, 7, 14].map { NSRange(location: $0, length: 4) })
        canvas.moveToEndOfDocument(nil)
        try press("x", [])
        canvas.insertText("x", replacementRange: atCaret)
        #expect(document.storage.string == text + "x")

        // Two in one line: what is after the line stays.
        canvas.selectionManager.setSelectedRanges([1, 3].map { NSRange(location: $0, length: 0) })
        try press("k", .control)
        canvas.deleteToEndOfLine(nil)
        #expect(document.storage.string.hasSuffix("\nlong 2\nlong 3\nx"))
    }

    /// With the caret at the end and the text scrolled away from it, the text view fails in the middle, and hears of nothing after.
    @Test("An edit is taken back wherever the caret and the text in sight are, and the editor goes on", arguments: [
        (0, true), (200, true), (200, false), (399, false),
    ])
    func takesBack(line: Int, isAtEnd: Bool) async throws {
        let folder  = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.lines, in: folder)
        let canvas  = try #require(surface.canvas as? TextView)
        let end     = NSRange(location: document.storage.length, length: 0)
        let atCaret = NSRange(location: NSNotFound, length: 0)
        place(surface)
        surface.takeKeyboard()
        surface.select(end)
        for _ in 0..<30 {
            try press("\r", [])
            canvas.insertText("more", replacementRange: atCaret)
        }
        let changed = document.storage.string
        for (act, text) in [({ canvas.undoManager?.undo() }, Self.lines), ({ canvas.undoManager?.redo() }, changed)] {
            canvas.selectionManager.setSelectedRange(NSRange(location: isAtEnd ? document.storage.length : 0, length: 0))
            canvas.scroll(CGPoint(x: 0, y: try #require(surface.frame(of: line..<(line + 1))).minY))
            while document.storage.string != text, canvas.undoManager?.canUndo == true || text == changed { act() }
            #expect(document.storage.string == text)
            #expect(canvas.selectionManager.textSelections.count == 1)
        }

        // It is still heard of what is typed.
        try press("x", [])
        canvas.insertText("x", replacementRange: atCaret)
        #expect(document.saveState == .edited)
        try await wait { folder.text("Notes.swift") == document.storage.string }
    }

    /// What the text view keeps of the end of a long text shares its characters with that, and would be another one by then.
    @Test("What was written over to the end of a long text comes back as it was")
    func takesBackTheEnd() async throws {
        let folder  = try ProjectFolder()
        let (document, surface) = try await editor(of: "", in: folder)
        let canvas  = try #require(surface.canvas as? TextView)
        place(surface)
        surface.takeKeyboard()
        func write(_ letter: String, _ lines: Int, from place: Int, to end: Int) throws {
            surface.select(NSRange(location: place, length: end - place))
            try press("v")
            let text = String(repeating: String(repeating: letter, count: 39) + "\n", count: lines)
            canvas.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        try write("a", 125, from: 0, to: 0)
        try write("b", 500, from: 0, to: 0)
        let text = document.storage.snapshot
        for (letter, lines, start, end) in [("c", 175, 0, 0), ("d", 275, 3_586, 25_000), ("e", 275, 0, 25_000)] {
            try write(letter, lines, from: start, to: end)
            canvas.undoManager?.undo()
            #expect(document.storage.mutableString.isEqual(to: text), "after \(letter)")
        }
    }

    @Test("An accent is taken back with its letter, and the caret is where it was")
    func takesBackAnAccent() async throws {
        let folder  = try ProjectFolder()
        let (document, surface) = try await editor(of: "caf\n", in: folder)
        let canvas  = try #require(surface.canvas as? TextView)
        let atCaret = NSRange(location: NSNotFound, length: 0)
        place(surface)
        surface.takeKeyboard()
        surface.select(NSRange(location: 3, length: 0))
        try press("", .option)
        canvas.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: atCaret)
        try press("e", [])
        canvas.insertText("é", replacementRange: atCaret)
        try press("s", [])
        canvas.insertText("s", replacementRange: atCaret)
        #expect(document.storage.string == "cafés\n")
        canvas.undoManager?.undo()
        #expect(document.storage.string == "café\n")
        canvas.undoManager?.undo()
        #expect(document.storage.string == "caf\n" && surface.selection == NSRange(location: 3, length: 0))
        canvas.undoManager?.redo()
        #expect(document.storage.string == "café\n" && surface.selection == NSRange(location: 4, length: 0))
    }

    // MARK: Whole lines

    @Test("Tab moves lines in and ⇧Tab out, the caret stays on its words, and each is taken back in one step")
    func movesLines() async throws {
        let folder = try ProjectFolder()
        let text   = "if a {\n    b\nc\n}\n"
        let (document, surface) = try await editor(of: text, in: folder)
        place(surface)
        surface.takeKeyboard()

        // There is nothing to take away, and the caret stays in the text.
        try press("\u{19}", .shift)
        #expect(document.storage.string == text && surface.selection == NSRange(location: 0, length: 0))
        window.sendEvent(try key("x", code: 7))
        #expect(document.storage.string == "x" + text)
        surface.canvas.undoManager?.undo()

        surface.select(NSRange(location: 11, length: 3))
        try press("\t", [])
        #expect(document.storage.string == "if a {\n        b\n    c\n}\n")
        #expect(surface.selection == NSRange(location: 15, length: 7))
        try press("\u{19}", .shift)
        #expect(document.storage.string == text && surface.selection == NSRange(location: 11, length: 3))
        try press("[")
        #expect(document.storage.string == "if a {\nb\nc\n}\n" && surface.selection == NSRange(location: 7, length: 3))
        for _ in 0..<3 { surface.canvas.undoManager?.undo() }
        #expect(document.storage.string == text)

        // In one line it takes the place of what is selected.
        surface.select(NSRange(location: 11, length: 1))
        try press("\t", [])
        #expect(document.storage.string == "if a {\n        \nc\n}\n")
    }

    @Test("⌘/ makes lines comments, and text again with what was selected still so", arguments: [
        ("a.swift", "let a\n\nlet b\n", "//let a\n\n//let b\n"),
        ("a.md", "one\n\ntwo\n", "<!--one-->\n\n<!--two-->\n"),
        ("a.html", "<p>\n\n</p>\n", "<!--<p>-->\n\n<!--</p>-->\n"),
        ("a.txt", "one\n\ntwo\n", "one\n\ntwo\n"),
    ])
    func comments(name: String, text: String, commented: String) async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: text, named: name, in: folder)
        place(surface)
        surface.takeKeyboard()
        surface.select(NSRange(location: 1, length: (text as NSString).length - 3))
        let selection = surface.selection
        try press("/")
        #expect(document.storage.string == commented)
        // Above the 7 on many keyboards.
        try press("/", [.command, .shift])
        #expect(document.storage.string == text && surface.selection == selection)

        let preview = try await editor(of: text, named: name, in: folder, isPreview: true)
        place(preview.surface)
        preview.surface.takeKeyboard()
        try press("/")
        try press("]")
        #expect(preview.document.storage.string == text)
    }

    // MARK: Brackets

    @Test("The bracket that goes with the one before a caret is shown for a moment, as long as it is in sight")
    func showsBrackets() async throws {
        let folder = try ProjectFolder()
        let text   = "func a(b: [Int]) {\n    c(b[0])\n}\n" + String(repeating: "\n", count: 200) + "{}}"
        let (_, surface) = try await editor(of: text, in: folder)
        place(surface)
        let canvas = try #require(surface.canvas as? TextView)
        func shown(before places: Int...) -> [Int] {
            canvas.selectionManager.setSelectedRanges(places.map { NSRange(location: $0, length: 0) })
            return canvas.emphasisManager?.getEmphases(for: "brackets").map(\.range.location) ?? []
        }

        // Behind one that opens, one that closes, none, and behind one each.
        #expect(shown(before: 7) == [15])
        #expect(shown(before: 32) == [17])
        #expect(shown(before: 8).isEmpty)
        #expect(shown(before: 11, 27).sorted() == [14, 28])
        // The caret itself is far down.
        #expect(shown(before: (text as NSString).length).isEmpty)
    }

    @Test("The caret may be beside a bracket far out of sight as others write", arguments: [true, false])
    func leavesBrackets(isAbove: Bool) async throws {
        let folder = try ProjectFolder()
        let lines  = (1...600).map { "func a\($0)() {\n}\n" }.joined()
        let (document, surface) = try await editor(of: lines, in: folder)
        place(surface)
        surface.takeKeyboard()
        let first = (lines as NSString).range(of: "}").upperBound
        let last  = (lines as NSString).range(of: "{", options: .backwards).upperBound
        surface.select(NSRange(location: isAbove ? first : last, length: 0))
        surface.canvas.scroll(CGPoint(x: 0, y: isAbove ? surface.canvas.frame.height : 0))

        surface.apply([TextEdit(range: NSRange(location: 0, length: 0), text: "// new\n")])
        #expect(surface.selection == NSRange(location: (isAbove ? first : last) + 7, length: 0))
        #expect(document.storage.string == "// new\n" + lines)
    }

    @Test("Many lines may go as soon as they came, while what was there before is still being read")
    func leavesMuch() async throws {
        let folder = try ProjectFolder()
        let blocks = String(repeating: "a {\n    b {\n        c()\n    }\n}\n", count: 1_000)
        let (document, surface) = try await editor(of: blocks, in: folder)
        place(surface)

        let most = NSRange(location: 100, length: (blocks as NSString).length - 100)
        for _ in 1...20 {
            surface.apply([TextEdit(range: most, text: "")])
            try await Task.sleep(for: .milliseconds(5))
            surface.apply([TextEdit(range: NSRange(location: 100, length: 0), text: (blocks as NSString).substring(with: most))])
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(document.storage.string == blocks)
    }

    // MARK: Colours

    /// The words of a line as they are laid out, each with its colour. Empty for a line that is not.
    private func words(of line: Int, in surface: CodeEditorSurface) throws -> [(text: String, color: NSColor)] {
        let canvas = try #require(surface.canvas as? TextView)
        canvas.layoutSubtreeIfNeeded()
        let place  = try #require(canvas.layoutManager.textLineForIndex(line))
        return place.data.lineFragments.flatMap { row -> [(String, NSColor)] in
            guard case .text(let drawn) = row.data.contents.first?.data else { return [] }

            return (CTLineGetGlyphRuns(drawn) as? [CTRun] ?? []).compactMap { run in
                let part  = CTRunGetStringRange(run)
                let color = (CTRunGetAttributes(run) as NSDictionary)[NSAttributedString.Key.foregroundColor] as? NSColor
                let range = NSRange(location: place.range.location + part.location, length: part.length)
                return color.map { (canvas.textStorage.mutableString.substring(with: range), $0) }
            }
        }
    }

    private func color(_ kind: CodeToken.Kind?, _ theme: CoCoTheme = .graphite, _ appearance: ColorScheme = .light) throws -> NSColor {
        let palette = EditorThemeMapper.palette(for: theme, appearance: appearance)
        return NSColor(try kind.map { try #require(palette.syntax[$0]) } ?? palette.text)
    }

    @Test("Words have the colours of the chat, and the text itself has none")
    func colorsWords() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "struct Row: View { // one\n    @State var a = \"b\"\n}\n", in: folder)
        place(surface)
        try await wait { (try? words(of: 0, in: surface).count) ?? 0 > 1 }
        let first  = try words(of: 0, in: surface).map { ($0.text.trimmingCharacters(in: .whitespacesAndNewlines), $0.color) }
        let second = try words(of: 1, in: surface).map { ($0.text.trimmingCharacters(in: .whitespacesAndNewlines), $0.color) }
        for (word, kind) in [("struct", CodeToken.Kind.keyword), ("Row", .type), ("View", .type), ("// one", .comment)] {
            #expect(try first.contains { try $0.0 == word && $0.1 == color(kind) }, "\(word)")
        }
        for (word, kind) in [("@State", CodeToken.Kind.keyword), ("var", .keyword), ("\"b\"", .string), ("a =", nil)] {
            #expect(try second.contains { try $0.0 == word && $0.1 == color(kind) }, "\(word)")
        }
        #expect(document.storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) == nil)
    }

    @Test("What is typed at the end of a word has its colour at once", arguments: [false, true])
    func colorsTheEnd(isPreview: Bool) async throws {
        let folder  = try ProjectFolder()
        let (document, surface) = try await editor(of: "// one", in: folder, isPreview: isPreview)
        place(surface)
        try await wait { (try? words(of: 0, in: surface).first?.color) == (try? color(.comment)) }
        if isPreview {
            surface.apply([TextEdit(range: NSRange(location: 6, length: 0), text: "s")])
        } else {
            surface.select(NSRange(location: 6, length: 0))
            try #require(surface.canvas as? TextView).insertText("s")
        }
        #expect(document.storage.string == "// ones")
        let words = try words(of: 0, in: surface)
        #expect(try words.map(\.text) == ["// ones"] && words.first?.color == color(.comment))
    }

    @Test("Every line has its colour as it comes into sight, whatever was written before it")
    func colorsWhatComes() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: "/*\n" + Self.lines + "*/\n", in: folder).surface
        place(surface)
        let comment = try color(.comment)
        try await wait { (try? words(of: 1, in: surface).first?.color) == comment }
        surface.apply([TextEdit(range: NSRange(location: 3, length: 0), text: "line 0\nline 0\nline 0\n")])
        for line in [300, 1, 200, 402] {
            surface.reveal(line: line + 1, column: 1)
            let words = try words(of: line, in: surface)
            #expect(words.count == 1 && words.first?.color == comment, "\(line)")
        }
    }

    @Test("Another theme or font changes all of it at once, and leaves the line at the top where it is")
    func changesItsLooks() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: Self.lines.replacing("line", with: "let"), in: folder).surface
        place(surface)
        surface.reveal(line: 200, column: 1)
        try await wait { (try? words(of: 199, in: surface).first?.color) == (try? color(.keyword)) }
        // The one the top edge goes through. Those under it move as it grows.
        let height = try #require(surface.frame(of: 0..<1)).height
        let top    = try #require((0..<400).first { try place(of: $0, in: surface) > -height })
        let before = try place(of: top, in: surface)

        surface.show(EditorStyle(theme: .nord, appearance: .dark, typography: .default), isEditable: true)
        #expect(try words(of: 199, in: surface).first?.color == color(.keyword, .nord, .dark))
        #expect(try abs(self.place(of: top, in: surface) - before) < 1)

        surface.show(EditorStyle(theme: .nord, appearance: .dark, typography: EditorTypography(size: 18)), isEditable: true)
        #expect(try #require(surface.frame(of: 0..<1)).height > height + 4)
        #expect(try abs(self.place(of: top, in: surface) - before) < 1)
        #expect(surface.selection == NSRange(location: (Self.lines.replacing("line", with: "let") as NSString).range(of: "let 200\n").location, length: 0))
    }

    @Test("A line is as tall as one in the chat, a whole number of points", arguments: [
        EditorTypography(), EditorTypography(size: 11, lineSpacing: 5), EditorTypography(size: 18, lineSpacing: 0),
    ])
    func height(typography: EditorTypography) {
        let style  = EditorStyle(theme: .graphite, appearance: .light, typography: typography)
        let height = (style.font.ascender - style.font.descender + style.font.leading) * style.lineHeightMultiple
        #expect(style.lineHeight == style.lineHeight.rounded() && abs(height - style.lineHeight) < 0.000_1)
        #expect(style.lineHeight == NSLayoutManager().defaultLineHeight(for: style.font) + typography.lineSpacing)
    }

    // MARK: Line numbers

    @Test("The numbers of the lines go as far as the text does, which makes room for one more digit")
    func numbersLines() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: String(repeating: "a\n", count: 998), in: folder).surface
        place(surface)
        let canvas  = try #require(surface.canvas as? TextView)
        func numbers(in view: NSView) -> LineNumbers? { view as? LineNumbers ?? view.subviews.lazy.compactMap(numbers).first }
        let numbers = try #require(numbers(in: surface.view))
        #expect(canvas.convert(numbers.bounds, from: numbers).minY == 0 && numbers.frame.height == canvas.frame.height)
        // Those that nobody has seen yet are as tall as the others.
        #expect(try abs(canvas.frame.height - 999 * #require(surface.frame(of: 0..<1)).height) < 0.01)
        let width   = numbers.frame.width
        #expect(canvas.textInsets.left == width && canvas.accessibilityFrame(for: NSRange(location: 0, length: 1)).minX == width)

        surface.apply([TextEdit(range: NSRange(location: 0, length: 0), text: "b\nc\n")])
        canvas.layoutSubtreeIfNeeded()
        #expect(numbers.frame.width > width + 4 && canvas.textInsets.left == numbers.frame.width)
        #expect(numbers.frame.height == canvas.frame.height)
        // A click beside the text is not for them.
        #expect(numbers.hitTest(.zero) == nil)
    }

    // MARK: Copying, and the menu

    @Test("Words are copied without their looks, and nothing is where none are selected")
    func copies() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "let a = 1\nlet b = 2\n", in: folder)
        place(surface)
        let canvas = try #require(surface.canvas as? CodeTextView)
        let board  = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        canvas.pasteboard = board
        func isOffered(_ action: Selector) -> Bool { canvas.validateMenuItem(NSMenuItem(title: "", action: action, keyEquivalent: "")) }
        board.clearContents()
        board.setString("before", forType: .string)

        surface.select(NSRange(location: 4, length: 0))
        canvas.copy(self)
        canvas.cut(self)
        #expect(board.string(forType: .string) == "before" && document.storage.string == "let a = 1\nlet b = 2\n")
        #expect(!isOffered(#selector(NSText.copy(_:))) && !isOffered(#selector(NSText.cut(_:))) && isOffered(#selector(NSText.paste(_:))))

        canvas.selectionManager.setSelectedRanges([NSRange(location: 4, length: 1), NSRange(location: 14, length: 5)])
        #expect(isOffered(#selector(NSText.copy(_:))) && isOffered(#selector(NSText.cut(_:))))
        canvas.copy(self)
        #expect(board.string(forType: .string) == "a\nb = 2" && board.types?.contains(.rtf) == false)
        canvas.cut(self)
        #expect(document.storage.string == "let  = 1\nlet \n")
        surface.canvas.undoManager?.undo()
        #expect(document.storage.string == "let a = 1\nlet b = 2\n")

        let preview = try await editor(of: "one\n", in: folder, isPreview: true).surface
        let words   = try #require(preview.canvas as? CodeTextView)
        words.pasteboard = board
        preview.select(NSRange(location: 0, length: 3))
        words.cut(self)
        #expect(board.string(forType: .string) == "a\nb = 2")
        words.copy(self)
        #expect(board.string(forType: .string) == "one" && words.string == "one\n")
    }

    @Test("Others may add to the menu of a right click, and hear where it was")
    func opensMenu() async throws {
        let folder  = try ProjectFolder()
        let surface = try await editor(of: "one\ntwo\n", in: folder).surface
        place(surface)
        let canvas  = try #require(surface.canvas as? CodeTextView)
        let line    = try #require(surface.frame(of: 1..<2))
        let click   = try #require(NSEvent.mouseEvent(
            with         : .rightMouseDown,
            location     : canvas.convert(CGPoint(x: line.maxX - 20, y: line.midY), to: nil),
            modifierFlags: [],
            timestamp    : 0,
            windowNumber : window.windowNumber,
            context      : nil,
            eventNumber  : 0,
            clickCount   : 1,
            pressure     : 1
        ))
        canvas.onMenu = { [weak canvas] menu, event in
            let place = canvas.flatMap { $0.layoutManager.textOffsetAtPoint($0.convert(event.locationInWindow, from: nil)) }
            menu.addItem(withTitle: "Add Comment at \(place ?? -1)", action: nil, keyEquivalent: "")
        }
        let menu    = try #require(canvas.menu(for: click))
        canvas.willOpenMenu(menu, with: click)
        #expect(menu.items.map(\.title) == ["Cut", "Copy", "Paste", "Add Comment at 7"])
    }

    // MARK: Its search

    /// The outlines of what is marked: of the one the person is at, and of the others.
    private func marks(in surface: CodeEditorSurface) throws -> (current: CGRect, others: CGRect) {
        let layers = try #require(surface.canvas.layer?.sublayers).compactMap { $0 as? CAShapeLayer }.filter { $0.zPosition < 0 }
        let isOne  = try #require(layers.count == 2 ? layers.firstIndex { $0.strokeColor != nil } : nil)
        let boxes  = layers.map { $0.path?.boundingBoxOfPath ?? .null }
        return (boxes[isOne], boxes[1 - isOne])
    }

    @Test("⌘F in the text opens the search, and nowhere else")
    func searches() async throws {
        let folder   = try ProjectFolder()
        let (document, surface) = try await editor(of: "one two one\n", in: folder)
        let neighbor = Neighbor(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        place(surface, beside: neighbor)
        let search   = document.search

        // Somewhere else it is for somebody else.
        window.makeFirstResponder(neighbor)
        try press("f")
        #expect(!search.isOpen)

        surface.takeKeyboard()
        try press("g")
        #expect(!search.isOpen)
        try press("f")
        #expect(search.isOpen && search.wantsKeyboard && !search.replaces)
        search.query.words = "one"
        try await wait { search.places.count == 2 }
        #expect(surface.selection == NSRange(location: 0, length: 3))

        try press("g")
        #expect(surface.selection == NSRange(location: 8, length: 3))
        try press("G", [.command, .shift])
        #expect(surface.selection == NSRange(location: 0, length: 3))

        // Esc beside it is not for it, and closes it in the text.
        window.makeFirstResponder(neighbor)
        NSApplication.shared.sendEvent(try escape())
        #expect(search.isOpen)
        surface.takeKeyboard()
        NSApplication.shared.sendEvent(try escape())
        #expect(!search.isOpen)

        try press("f", [.command, .option])
        #expect(search.isOpen && search.replaces)
        // While its own field has the keyboard, too.
        search.wantsKeyboard = false
        search.hasKeyboard   = true
        window.makeFirstResponder(neighbor)
        try press("f")
        #expect(search.wantsKeyboard)
    }

    @Test("Found words are marked where they are, in every row of a long line and wherever the text is scrolled to")
    func marksPlaces() async throws {
        let folder = try ProjectFolder()
        let text   = Self.words + "\n" + Self.lines
        let (document, surface) = try await editor(of: text, in: folder)
        place(surface)
        surface.takeKeyboard()
        try press("f")

        for words in ["word31", "line 200\n", "line 7\n"] {
            document.search.query.words = words
            try await wait { !document.search.isLooking && document.search.current != nil }
            let place = (text as NSString).range(of: words)
            #expect(document.search.places == [place] && surface.selection == place)
            #expect(surface.canvas.visibleRect.contains(try marks(in: surface).current.insetBy(dx: 1, dy: 1)))
            let frame = surface.canvas.accessibilityFrame(for: NSRange(location: place.location, length: 5))
            let mark  = try marks(in: surface).current
            #expect(abs(mark.minX + 1 - frame.minX) < 1 && abs(mark.minY - frame.minY) < 2, "\(words)")
        }

        // Only what is in sight is drawn, and it is drawn again as that changes.
        document.search.query.words = "line"
        try await wait { document.search.places.count == 400 }
        let sight = surface.canvas.visibleRect
        #expect(try marks(in: surface).others.height < sight.height + 60)
        surface.reveal(line: 390, column: 1)
        #expect(try marks(in: surface).others.intersects(surface.canvas.visibleRect))
        #expect(surface.canvas.visibleRect.minY > sight.maxY)

        document.search.close()
        #expect(try marks(in: surface).others.isEmpty && marks(in: surface).current.isEmpty)
    }

    @Test("The line the caret was on is drawn again as the search goes elsewhere, with the keyboard in its own field")
    func drawsAgain() async throws {
        let folder   = try ProjectFolder()
        let neighbor = Neighbor(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        let (_, surface) = try await editor(of: Self.lines, in: folder)
        place(surface, beside: neighbor)
        surface.reveal(line: 2, column: 1)
        window.makeFirstResponder(neighbor)
        // The view itself never says so in a window that is not shown.
        let layer = try #require(surface.canvas.layer)

        for go in [{ surface.select(NSRange(location: 14, length: 4)) }, { surface.reveal(line: 5, column: 1) }] {
            surface.canvas.display()
            #expect(!layer.needsDisplay())
            go()
            #expect(layer.needsDisplay())
        }
    }

    @Test("Replacing all is undone in one step, and leaves the text in sight where it is", arguments: [400, 1_200])
    func replacesAll(count: Int) async throws {
        let folder = try ProjectFolder()
        let lines  = (1...count).map { "line \($0)\n" }.joined()
        let (document, surface) = try await editor(of: lines, in: folder)
        place(surface)
        surface.takeKeyboard()
        surface.reveal(line: 200, column: 1)
        try press("f")
        document.search.query.words = "line"
        document.search.replacement = "row\nand"
        try await wait { document.search.places.count == count }
        let top   = try #require((0..<count).first { try place(of: $0, in: surface) >= 0 })
        let place = try place(of: top, in: surface)

        await document.search.replaceAll()
        #expect(document.storage.string == lines.replacing("line", with: "row\nand"))
        // Each line is two by now, also the one that the top edge goes through.
        let height = try #require(surface.frame(of: 0..<1)).height
        #expect(try abs(self.place(of: 2 * top, in: surface) - place) < height + 1)
        surface.canvas.undoManager?.undo()
        #expect(document.storage.string == lines)
    }

    @Test("It is made in any appearance: what is in Details has one of its own, and more contrast is another", arguments: [
        NSAppearance.Name.vibrantLight, .vibrantDark, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
        .accessibilityHighContrastVibrantLight, .accessibilityHighContrastVibrantDark,
    ])
    func appears(in name: NSAppearance.Name) async throws {
        let folder   = try ProjectFolder(["Notes.swift": "let a = 1\n"])
        let document = EditorDocument(url: folder.url("Notes.swift"), folder: folder.root, files: EditorFileStore())
        await document.open()
        try #require(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
            let surface = CodeEditorSurface(
                document: document,
                style   : EditorStyle(theme: .graphite, appearance: .light, typography: .default),
                grammars: BundledGrammars()
            )
            #expect(surface.view.subviews.isEmpty == false)
        }
    }

    @Test("An editor that is let go of is gone, also with its search open", arguments: [false, true])
    func isFreed(isSearching: Bool) async throws {
        let folder = try ProjectFolder()
        weak var surface: CodeEditorSurface?
        weak var canvas : NSView?
        weak var storage: NSTextStorage?
        do {
            let new = try await editor(of: Self.lines, in: folder)
            place(new.surface)
            new.surface.takeKeyboard()
            if isSearching {
                try press("f")
                new.document.search.query.words = "line"
            }
            (surface, canvas, storage) = (new.surface, new.surface.canvas, new.document.storage)
            #expect(surface != nil && canvas != nil && storage != nil)
        }
        window.contentView = NSView()
        try await wait { surface == nil && canvas == nil && storage == nil }
    }

    /// The system may have the text for longer, and that hears of any scroll view made in the place of its own.
    @Test("The text of a closed file does not lay out all of its lines")
    func restsOnceClosed() async throws {
        let folder  = try ProjectFolder()
        var surface = try await editor(of: Self.lines, in: folder).surface as CodeEditorSurface?
        place(try #require(surface))
        let canvas  = try #require(surface?.canvas as? CodeTextView)
        surface = nil
        window.contentView = NSView()
        try await wait { canvas.enclosingScrollView == nil }
        // At the first it only takes on another width.
        for _ in 0..<2 { canvas.updatedViewport(.zero) }
        #expect(canvas.subviews.count < 100)
    }
}
#endif
