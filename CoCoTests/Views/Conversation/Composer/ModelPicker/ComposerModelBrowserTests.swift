#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@Suite("Model browser")
struct ComposerModelBrowserTests {

    private let current = ModelSelection(provider: .codex, model: "gpt-5.4", effort: .high)

    private func browser(offering offered: [ModelProvider]) -> ComposerModelBrowser {
        ComposerModelBrowser(for: current, offered: offered, catalogue: { _ in nil })
    }

    @Test("With nobody signed in anywhere, it says so and still shows what the chat is with", arguments: [ComposerModelBrowser.Key.up, .down, .enter])
    func nothingOffered(key: ComposerModelBrowser.Key) {
        var browser = browser(offering: [])
        #expect(browser.hasNothingUsable)
        #expect(browser.rail == [.codex])
        #expect(browser.rows.map(\.selection) == [current])

        let outcome = browser.press(key)
        if case .choose(let item) = outcome { #expect(item.selection == current) }
        browser.search("no such model")
        #expect(browser.rows.isEmpty && browser.press(.enter) == .handled)
    }

    @Test("The provider of the chat is there when it is not offered, before those that are")
    func currentStays() {
        let browser = browser(offering: [.claudeCode, .ollama])
        #expect(browser.rail == [.codex, .claudeCode, .ollama])
        #expect(browser.provider == .codex)
        #expect(!browser.isConnected && !browser.hasNothingUsable)
        #expect(browser.rows.map(\.selection) == [current])
    }

    @Test("A provider that is signed out while the browser is open does not move the person to another")
    func signedOutWhileOpen() {
        let before = browser(offering: [.claudeCode, .codex])
        let after  = before.relisted(browser(offering: [.claudeCode]))
        #expect(after.provider == .codex)
        #expect(after.rows.contains { $0.isCurrent && $0.selection == current })
    }
}
#endif
