#if os(macOS)
import AppKit
import Testing
@testable import CoCo

/// What the shortcuts of the editor do, pressed or chosen.
@MainActor
@Suite("Editor commands", .serialized, .timeLimit(.minutes(1)))
final class EditorCommandsTests: EditorBench {

    @Test("Each language is commented with its own mark", arguments: [
        ("a.swift", "//"), ("a.c", "//"), ("a.m", "//"), ("a.js", "//"), ("a.ts", "//"), ("a.jsonc", "//"),
        ("a.py", "#"), ("a.sh", "#"), ("a.yaml", "#"), ("a.toml", "#"),
    ])
    func marks(name: String, mark: String) {
        let marks = EditorLanguage(fileNamed: name).commentMarks
        #expect(marks.open == mark && marks.close.isEmpty)
    }

    @Test("Lines are duplicated, moved and commented by their keys, each taken back in one step")
    func changesLines() async throws {
        let folder = try ProjectFolder()
        let text   = "one\ntwo\n"
        let (document, surface) = try await editor(of: text, in: folder)
        place(surface)
        surface.takeKeyboard()
        surface.select(NSRange(location: 0, length: 0))
        let undo = try #require((surface.canvas as? CodeTextView)?.undoManager)

        for (key, modifiers, result): (String, NSEvent.ModifierFlags, String) in [
            ("d", .command, "one\none\ntwo\n"),
            ("]", [.command, .option], "two\none\n"),
            ("/", .command, "//one\ntwo\n"),
        ] {
            surface.select(NSRange(location: 0, length: 0))
            try press(key, modifiers)
            #expect(document.storage.string == result)
            undo.undo()
            #expect(document.storage.string == text)
        }

        surface.select(NSRange(location: 4, length: 0))
        try press("[", [.command, .option])
        #expect(document.storage.string == "two\none\n" && surface.selection == NSRange(location: 0, length: 0))
    }

    @Test("A chosen shortcut takes the place of the default, and nothing is changed without the keyboard")
    func followsChosenKeys() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: "one\n", in: folder)
        place(surface)
        surface.takeKeyboard()
        surface.shortcuts[.duplicateLine] = ShortcutBinding(key: "j", modifiers: .command)

        try press("d")
        #expect(document.storage.string == "one\n")
        try press("j")
        #expect(document.storage.string == "one\none\n")

        window.makeFirstResponder(nil)
        surface.perform(.duplicateLine)
        #expect(document.storage.string == "one\none\n")
    }

    @Test("Font zoom stops where Settings does, and goes back to the size it started with")
    func zooms() {
        let services = AppServices.makePreviewServices()
        let range    = OnboardingViewModel.editorFontSizeRange
        for _ in 0..<20 { services.zoomEditorFont(by: 1) }
        #expect(services.activeEditorFontSize == range.upperBound)
        for _ in 0..<20 { services.zoomEditorFont(by: -1) }
        #expect(services.activeEditorFontSize == range.lowerBound)
        services.zoomEditorFont(by: nil)
        #expect(services.activeEditorFontSize == EditorTypography.default.size)
    }

    @Test("Tabs are gone through from the last around to the first, and all closed")
    func tabs() async throws {
        let folder  = try ProjectFolder(["a.swift": "a", "b.swift": "b"])
        let session = EditorSession(folder: folder.root, files: EditorFileStore())
        session.open(folder.url("a.swift"))
        session.open(folder.url("b.swift"))
        try await wait { session.tabs.allSatisfy { $0.phase == .open } }

        session.choose(offset: 1)
        #expect(session.active?.name == "a.swift")
        session.choose(offset: -1)
        #expect(session.active?.name == "b.swift")

        await session.closeAll()
        #expect(session.tabs.isEmpty)
    }
}
#endif
