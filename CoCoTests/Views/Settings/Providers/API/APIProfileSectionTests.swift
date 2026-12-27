#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("API profile section")
struct APIProfileSectionTests {

    @Test("Choosing another server keeps the rows that both have, and never shows the address of the other")
    func switching() async throws {
        let stage = await APIProfileStage()
        defer { stage.window.close() }
        await stage.wait { stage.addressField?.stringValue == "http://localhost:11434" }
        let field = try #require(stage.addressField)

        for kind in [APIProfileKind.openRouter, .cliProxy, .ollama] {
            stage.choice.kind = kind
            await stage.wait { field.stringValue == kind.suggestedBaseURL }
            #expect(stage.addressField === field, "\(kind) has a card of its own")
            #expect(field.stringValue == kind.suggestedBaseURL)
        }
    }

    @Test("An address typed for one server is not another's, and is still there on the way back")
    func typing() async throws {
        let stage = await APIProfileStage()
        defer { stage.window.close() }
        await stage.wait { stage.addressField?.stringValue == "http://localhost:11434" }
        let field = try #require(stage.addressField)

        stage.window.makeFirstResponder(field)
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.insertText("http://mini.local", replacementRange: NSRange(location: 0, length: (field.stringValue as NSString).length))
        await stage.wait { false }

        stage.choice.kind = .openRouter
        await stage.wait { field.stringValue == "https://openrouter.ai/api" && field.currentEditor() == nil }
        #expect(field.stringValue == "https://openrouter.ai/api")
        #expect(field.currentEditor() == nil, "Nobody types in the address of another server")

        stage.choice.kind = .ollama
        await stage.wait { field.stringValue == "http://mini.local" }
        #expect(field.stringValue == "http://mini.local")
        #expect(stage.store(.ollama)?.configuration.baseURLString == "")
        #expect(stage.store(.openRouter)?.configuration.baseURLString == "")
    }

    @Test("The management key opens with CLIProxyAPI, and is gone with it")
    func conditional() async {
        let stage = await APIProfileStage()
        defer { stage.window.close() }

        for (kind, count) in [(APIProfileKind.cliProxy, 2), (.ollama, 1), (.cliProxy, 2), (.openRouter, 1)] {
            try? stage.store(kind)?.setBaseURL(kind.suggestedBaseURL)
            stage.choice.kind = kind
            await stage.wait { stage.keyFields.count == count }
            #expect(stage.keyFields.count == count, "\(kind)")
        }
    }
}
#endif
