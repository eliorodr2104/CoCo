#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// What is at the end of the row of tabs.
@MainActor
@Suite("Status of the shown file", .serialized, .timeLimit(.minutes(1)))
final class EditorDocumentStatusTests: EditorBench {

    private static let numbers = "one\ntwo\nthree\nfour\nfive\nsix\n"

    private func show(_ document: EditorDocument) -> NSView {
        let view = NSHostingView(rootView: EditorDocumentStatus(document: document))
        window.contentView = view
        window.layoutIfNeeded()
        return view
    }

    @Test("It says nothing of the language and takes no room, until there is something to do", arguments: ["Notes.swift", "a.json", "a.txt", "a.zzz"])
    func empty(name: String) async throws {
        let folder   = try ProjectFolder()
        let document = try await editor(of: Self.numbers, named: name, in: folder).document
        #expect(show(document).fittingSize.width == 0)
        #expect(controls(.staticText) { show(document) }.isEmpty)
    }

    @Test("What an agent changed is counted there, and gone once it is kept")
    func changes() async throws {
        let folder   = try ProjectFolder()
        let document = try await editor(of: Self.numbers, in: folder).document
        document.activeAgent = { .claudeCode }
        try folder.write(Self.numbers.replacing("two\n", with: "2\n").replacing("five\n", with: "5\n"), to: "Notes.swift")
        await document.save()
        #expect(document.offered.count == 2)
        #expect(show(document).fittingSize.width > 40)
        document.keepAll()
        #expect(show(document).fittingSize.width == 0)
    }

    @Test("Lines to choose between are counted there")
    func conflicts() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await editor(of: Self.numbers, in: folder)
        surface.apply([TextEdit(range: NSRange(location: 4, length: 3), text: "mine")])
        try folder.write(Self.numbers.replacing("two\n", with: "theirs\n"), to: "Notes.swift")
        await document.save()
        try #require(document.conflicts.count == 1)
        let labels = controls(.button) { show(document) }.compactMap { $0.accessibilityLabel?() ?? $0.accessibilityTitle?() }
        #expect(labels == ["1 to choose"])
    }
}
#endif
