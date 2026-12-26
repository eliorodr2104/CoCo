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

    // MARK: - Efforts

    private static let ladder: [ReasoningEffort] = [.low, .medium, .high, .xhigh]

    /// Codex with a model that has levels of effort, one that has none, and Claude beside it.
    private func listed(_ selection: ModelSelection) -> ComposerModelBrowser {
        ComposerModelBrowser(
            for      : selection,
            offered  : [.codex, .claudeCode],
            catalogue: { provider in
                provider == .codex
                    ? [ModelInfo(id: "gpt-5.4", efforts: Self.ladder), ModelInfo(id: "plain", efforts: [])]
                    : [ModelInfo(id: "default", title: "Default", efforts: [.low, .max])]
            }
        )
    }

    @Test("Arrows and Tab go over the three columns, and Return and Space choose the effort they are on")
    func effortsByKey() {
        var browser = listed(current)
        #expect(browser.efforts == Self.ladder)
        #expect(browser.press(.space) == .ignored)

        #expect(browser.press(.right) == .handled)
        #expect(browser.region == .efforts && browser.highlightedEffort == .high)
        #expect(browser.press(.down) == .handled && browser.press(.down) == .handled)
        #expect(browser.highlightedEffort == .xhigh)
        #expect(browser.press(.enter) == .setEffort(.xhigh))
        #expect(browser.press(.up) == .handled && browser.press(.space) == .setEffort(.high))

        // The end of the columns holds the arrows, and Tab goes round.
        #expect(browser.press(.right) == .handled && browser.region == .efforts)
        let round: [(ComposerModelBrowser.Key, ComposerModelBrowser.Region)] = [
            (.left, .list), (.tab, .efforts), (.tab, .rail), (.backtab, .efforts), (.backtab, .list), (.left, .rail), (.left, .rail),
        ]
        for (key, region) in round {
            #expect(browser.press(key) == .handled)
            #expect(browser.region == region)
        }
    }

    @Test("A model without levels has no column of them, nor does another provider or a search")
    func effortsHidden() {
        var plain = listed(ModelSelection(provider: .codex, model: "plain", effort: .high))
        #expect(plain.efforts.isEmpty)
        #expect(plain.press(.right) == .handled && plain.region == .list)
        #expect(plain.press(.tab) == .handled && plain.region == .rail)
        #expect(plain.press(.tab) == .handled && plain.region == .list)

        var browser = listed(current)
        browser.highlight(ReasoningEffort.low)
        #expect(browser.region == .efforts && browser.highlightedEffort == .low)
        browser.show(.claudeCode)
        #expect(browser.efforts.isEmpty && browser.region == .list)
        browser.show(.codex)
        #expect(browser.efforts == Self.ladder)
        browser.search("gpt")
        #expect(browser.efforts.isEmpty && browser.press(.right) == .ignored)
    }

    @Test("Another model leaves only the efforts it has, and those of its own")
    func effortsFollowTheModel() {
        var browser = listed(current)
        browser.highlight(ReasoningEffort.xhigh)
        let same = browser.relisted(listed(ModelSelection(provider: .codex, model: "gpt-5.4", effort: .xhigh)))
        #expect(same.region == .efforts && same.highlightedEffort == .xhigh && same.effort == .xhigh)
        let plain = browser.relisted(listed(ModelSelection(provider: .codex, model: "plain", effort: .high)))
        #expect(plain.region == .list && plain.efforts.isEmpty && plain.highlightedEffort == nil)
        #expect(browser.rows.map(\.selection.model) == ["", "gpt-5.4", "plain"])
        #expect(browser.rows.map(\.hasEfforts) == [true, true, false])
    }

    @Test("A level only the agent knows is one like the others")
    func ownEfforts() throws {
        let deep    = try #require(ReasoningEffort(rawValue: "deep-think"))
        var browser = ComposerModelBrowser(
            for      : ModelSelection(provider: .antigravity, model: "m", effort: deep),
            offered  : [.antigravity],
            catalogue: { _ in [ModelInfo(id: "m", efforts: [.low, deep])] }
        )
        #expect(browser.press(.tab) == .handled)
        #expect(browser.press(.enter) == .setEffort(deep))
        #expect(deep.title(for: .antigravity) == "Deep Think")
    }

    // MARK: - What the agent told

    @Test("The models an agent told replace those CoCo knows, and leaving the choice to it stays possible")
    func liveModels() {
        func rows(_ selection: ModelSelection, _ models: [ModelInfo]?) -> [ComposerModelChoice.Item] {
            ComposerModelBrowser(for: selection, offered: [selection.provider], catalogue: { _ in models }).rows
        }
        let codex = ModelSelection(provider: .codex, model: "")
        #expect(rows(codex, nil).map(\.selection.model) == [""])
        #expect(rows(codex, [ModelInfo(id: "a", efforts: []), ModelInfo(id: "b", efforts: [])]).map(\.selection.model) == ["", "a", "b"])

        // Claude tells its own default, which is what an empty choice means there.
        let claude = rows(ModelSelection(provider: .claudeCode, model: ""), [ModelInfo(id: "default", efforts: [.low]), ModelInfo(id: "opus", efforts: [])])
        #expect(claude.map(\.selection.model) == ["default", "opus"])
        #expect(claude.map(\.isCurrent) == [true, false])
    }

    @Test("The highlight stays on its model when the list grows above it")
    func highlightStays() {
        func browser(_ ids: [String]) -> ComposerModelBrowser {
            ComposerModelBrowser(for: current, offered: [.codex], catalogue: { _ in ids.map { ModelInfo(id: $0, efforts: []) } })
        }
        let before = browser(["gpt-5.4"])
        let after  = before.relisted(browser(["new", "newer", "gpt-5.4"]))
        #expect(after.highlighted.map { after.rows[$0].selection.model } == "gpt-5.4")
    }
}
#endif
