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

    @Test("A model without levels has no column of them, nor does a search")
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
        #expect(browser.region == .list)
        browser.show(.codex)
        #expect(browser.efforts == Self.ladder)
        browser.search("gpt")
        #expect(browser.efforts.isEmpty && browser.press(.right) == .ignored)
    }

    /// Codex, whose model is chosen, and Claude with models that take different levels, one of them none.
    private func browsing(waiting: [ModelProvider] = [], claude: [ModelInfo]? = nil) -> ComposerModelBrowser {
        let models = claude ?? [
            ModelInfo(id: "opus", efforts: [.low, .medium, .high, .max], defaultEffort: .high),
            ModelInfo(id: "haiku", efforts: []),
            ModelInfo(id: "sonnet", efforts: [.low, .medium]),
        ]
        var browser = ComposerModelBrowser(
            for      : current,
            offered  : [.codex, .claudeCode],
            catalogue: { $0 == .codex ? [ModelInfo(id: "gpt-5.4", efforts: Self.ladder), ModelInfo(id: "plain", efforts: [])] : models }
        ).waiting(on: waiting)
        browser.show(.claudeCode)
        return browser
    }

    @Test("Beside another provider are the efforts of its first model, and then of the one the highlight is on")
    func effortsOfTheBrowsed() {
        var browser = browsing()
        #expect(browser.browsed?.selection.model == "opus" && browser.efforts == [.low, .medium, .high, .max])
        #expect(browser.press(.down) == .handled && browser.efforts.isEmpty)
        // There is no column to go to.
        #expect(browser.press(.right) == .handled && browser.region == .list)
        #expect(browser.press(.down) == .handled && browser.efforts == [.low, .medium])
        browser.highlight(0)
        #expect(browser.efforts == [.low, .medium, .high, .max])

        // Those of the chosen model stay where it is, wherever the highlight goes.
        browser.show(.codex)
        #expect(browser.press(.down) == .handled && browser.highlighted == 1)
        #expect(browser.browsed == nil && browser.efforts == Self.ladder)
    }

    @Test("Another provider has no efforts while its models are on their way, in a search, or when it has no models")
    func browsedWithoutEfforts() {
        let waiting = browsing(waiting: [.claudeCode])
        #expect(waiting.efforts.isEmpty && waiting.browsed == nil)
        let loaded = waiting.relisted(browsing())
        #expect(loaded.provider == .claudeCode && loaded.efforts == [.low, .medium, .high, .max])
        #expect(loaded.relisted(waiting).efforts.isEmpty)

        var searching = browsing()
        searching.search("opus")
        #expect(searching.efforts.isEmpty && searching.browsed == nil)
        #expect(browsing(claude: []).efforts.isEmpty)
    }

    @Test("An effort chosen beside another provider goes with its model, and leaves what is chosen alone")
    func effortOfTheBrowsed() {
        var browser = browsing()
        // On the one the model begins with, not the one of the chosen model.
        #expect(browser.press(.right) == .handled && browser.highlightedEffort == .high)
        #expect(browser.press(.down) == .handled && browser.press(.enter) == .setEffort(.max))
        #expect(browser.selection(taking: .max, from: current) == ModelSelection(provider: .claudeCode, model: "opus", effort: .max))

        browser.highlight(2)
        let next = browser.selection(taking: .low, from: current)
        #expect(next == ModelSelection(provider: .claudeCode, model: "sonnet", effort: .low))
        browser.show(.codex)
        #expect(browser.selection(taking: .low, from: current) == ModelSelection(provider: .codex, model: "gpt-5.4", effort: .low))
    }

    @Test("A refreshed list keeps the keys on the efforts of the browsed model")
    func relistsTheBrowsed() {
        var browser = browsing()
        #expect(browser.press(.down) == .handled && browser.press(.down) == .handled && browser.press(.right) == .handled)
        #expect(browser.region == .efforts && browser.highlightedEffort == .medium)
        let same = browser.relisted(browsing())
        #expect(same.region == .efforts && same.highlightedEffort == .medium && same.efforts == [.low, .medium])
    }

    @Test("Another model leaves only the efforts it has, and those of its own")
    func effortsFollowTheModel() {
        var browser = listed(current)
        browser.highlight(ReasoningEffort.xhigh)
        let same = browser.relisted(listed(ModelSelection(provider: .codex, model: "gpt-5.4", effort: .xhigh)))
        #expect(same.region == .efforts && same.highlightedEffort == .xhigh && same.effort == .xhigh)
        let plain = browser.relisted(listed(ModelSelection(provider: .codex, model: "plain", effort: .high)))
        #expect(plain.region == .list && plain.efforts.isEmpty && plain.highlightedEffort == nil)
        #expect(browser.rows.map(\.selection.model) == ["gpt-5.4", "plain"])
        #expect(browser.rows.map(\.hasEfforts) == [true, false])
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

    @Test("The models an agent told replace those CoCo knows, and leaving the choice to it is not one of them")
    func liveModels() {
        func rows(_ selection: ModelSelection, _ models: [ModelInfo]?) -> [ComposerModelChoice.Item] {
            ComposerModelBrowser(for: selection, offered: [selection.provider], catalogue: { _ in models }).rows
        }
        let codex = ModelSelection(provider: .codex, model: "")
        let listed = [ModelInfo(id: "a", efforts: []), ModelInfo(id: "b", efforts: [])]
        #expect(rows(codex, listed).map(\.selection.model) == ["a", "b"])
        #expect(rows(codex, [ModelInfo(id: "", efforts: [])] + listed).map(\.selection.model) == ["a", "b"])

        // Claude tells its own default, which is what an empty choice means there.
        let told = [ModelInfo(id: "default", efforts: [.low]), ModelInfo(id: "opus", efforts: [])]
        for saved in ["", "default"] {
            let claude = rows(ModelSelection(provider: .claudeCode, model: saved), told)
            #expect(claude.map(\.selection.model) == ["opus"] && claude.map(\.isCurrent) == [false])
        }
        #expect(rows(ModelSelection(provider: .claudeCode, model: ""), [told[0]]).map(\.isCurrent) == [true])
        // A server may have a model of that name.
        #expect(rows(ModelSelection(provider: .customAPI, model: "opus"), told).map(\.selection.model) == ["default", "opus"])
    }

    @Test("A chat that never chose a model keeps its effort, and has no row of its own, with models to choose or without")
    func withoutAModel() {
        let saved = ModelSelection(provider: .codex, model: "", effort: .high)
        func browser(_ models: [ModelInfo]?, _ offered: [ModelProvider] = [.codex]) -> ComposerModelBrowser {
            ComposerModelBrowser(for: saved, offered: offered, catalogue: { $0 == .codex ? models : nil })
        }
        for nothing in [browser(nil), browser([]), browser(nil, [])] {
            #expect(nothing.rows.isEmpty && nothing.highlighted == nil && nothing.effort == .high)
        }
        var listed = browser([ModelInfo(id: "a", efforts: [.low])])
        #expect(listed.rows.map(\.isCurrent) == [false] && listed.highlighted == 0)
        #expect(listed.efforts == ReasoningEffort.presets)
        #expect(listed.press(.enter) == .choose(listed.rows[0]))
        // Another agent has nothing to choose before it told its models.
        #expect(browser(nil, [.codex, .antigravity]).models(of: .antigravity).isEmpty)
    }

    // MARK: - Loading, failed, empty

    @Test("Loading, failed and empty lists are told apart, and a list that is there says nothing")
    func states() {
        func state(
            of provider: ModelProvider = .codex,
            _ models   : [ModelInfo]? = nil,
            change     : (inout ComposerModelBrowser.Sources) -> Void = { _ in }
        ) -> ComposerModelBrowser.ListState {
            var sources = ComposerModelBrowser.Sources(selection: current, offered: [.codex, .claudeCode, .cliProxy], catalogues: models.map { [provider: $0] } ?? [:])
            change(&sources)
            return sources.state(of: provider)
        }
        let silent = ComposerModelBrowser.ListState.empty("No models reported. Try Reload or check sign-in in Settings.")
        let listed = [ModelInfo(id: "a", efforts: [])]
        #expect(state() == silent && state([]) == silent && state(listed) == .listed)
        // Those CoCo knows beforehand are no answer of the agent's.
        #expect(state(of: .claudeCode) == .listed)
        #expect(state(of: .claudeCode) { $0.silent = [.claudeCode] } == silent)
        #expect(state { $0.errors = [.codex: "Why"]; $0.silent = [.codex] } == .failed("Why"))
        #expect(state(listed) { $0.errors = [.codex: "Why"]; $0.waiting = [.codex] } == .loading)
        // A server has no list to reload here, and one that is not offered has nothing to report.
        #expect(state(of: .cliProxy, [ModelInfo(id: "", efforts: [])]) == .empty("No models listed yet. Test the connection in Settings."))
        #expect(state(of: .antigravity) == .listed)
    }

    // MARK: - CLIProxyAPI

    /// CLIProxyAPI with the models `ids` beside the `offered` agents, of which Codex and Antigravity told theirs.
    private func carrying(
        _ ids    : [String],
        offered  : [ModelProvider],
        selection: ModelSelection? = nil
    ) -> ComposerModelBrowser {
        ComposerModelBrowser(
            for      : selection ?? current,
            offered  : offered,
            catalogue: { provider in
                switch provider {
                    case .cliProxy   : (ids.isEmpty ? [""] : ids).map { CLIProxyModel(id: $0).info }
                    case .codex      : [ModelInfo(id: "gpt-5.4", efforts: Self.ladder), ModelInfo(id: "gpt-5.4-mini", efforts: [])]
                    case .antigravity: [ModelInfo(id: "neon", title: "Gemini Neon", efforts: Self.ladder)]
                    default          : nil
                }
            }
        )
    }

    /// What is in a section, each model with who carries it.
    private func models(of section: ModelProvider, in browser: ComposerModelBrowser) -> [String] {
        browser.models(of: section).map { "\($0.selection.provider.rawValue):\($0.selection.model)" }
    }

    @Test("The models CLIProxyAPI carries are with those of their makers, after them, and a chat with one still goes through it")
    func carriedModels() {
        let browser = carrying(["claude-opus-4-6", "gemini-2.5-pro", "gpt-5.4", "o3"], offered: [.antigravity, .codex, .cliProxy])
        // Claude is not on this Mac and has the place CLIProxyAPI leaves.
        #expect(browser.rail == [.antigravity, .codex, .claudeCode])
        #expect(models(of: .codex, in: browser) == ["codex:gpt-5.4", "codex:gpt-5.4-mini", "cliProxy:gpt-5.4", "cliProxy:o3"])
        #expect(models(of: .antigravity, in: browser) == ["antigravity:neon", "cliProxy:gemini-2.5-pro"])
        #expect(models(of: .claudeCode, in: browser) == ["cliProxy:claude-opus-4-6"])
        #expect(browser.hasOwnPart(.codex) && !browser.hasOwnPart(.claudeCode))
        #expect(browser.rail.allSatisfy { !browser.isUnconnected($0) })

        // One heading for them, over the first.
        let rows = browser.rows
        #expect(rows.indices.map { browser.startsGroup(at: $0, in: rows) } == [false, false, true, false])
        #expect(rows.map(\.isCurrent) == [true, false, false, false])
        #expect(browser.efforts == Self.ladder)
    }

    @Test("CLIProxyAPI has a section of its own only for what fits nowhere else, and while it has no models")
    func fallback() {
        let some = carrying(["gpt-5.4", "grok-4", "my-model"], offered: [.codex, .cliProxy])
        #expect(some.rail == [.codex, .cliProxy])
        #expect(models(of: .cliProxy, in: some) == ["cliProxy:grok-4", "cliProxy:my-model"])
        let none = carrying([], offered: [.codex, .cliProxy])
        #expect(none.rail == [.codex, .cliProxy] && none.models(of: .cliProxy).isEmpty && none.hasOwnPart(.cliProxy))
        #expect(carrying(["gpt-5.4"], offered: [.codex]).rail == [.codex])
    }

    @Test("With CLIProxyAPI alone its models are all there, and none is said not to be connected", arguments: [
        ModelSelection(provider: .cliProxy, model: "gpt-5.4"), ModelSelection(provider: .cliProxy, model: ""), ModelSelection(provider: .codex, model: ""),
    ])
    func alone(selection: ModelSelection) {
        let browser = carrying(["claude-opus-4-6", "gpt-5.4"], offered: [.cliProxy], selection: selection)
        #expect(Set(browser.rail) == [.claudeCode, .codex] && browser.rail.contains(browser.provider))
        #expect(models(of: .codex, in: browser) == ["cliProxy:gpt-5.4"])
        #expect(browser.rail.allSatisfy { !browser.hasOwnPart($0) && !browser.isUnconnected($0) })
        #expect(!browser.hasNothingUsable)
        #expect(browser.models(of: .codex).map(\.isCurrent) == [selection.model == "gpt-5.4"])
        if selection.model == "gpt-5.4" { #expect(browser.provider == .codex && browser.efforts.isEmpty) }
    }

    @Test("A chat with CLIProxyAPI turned off says it is not connected where its model is, and not of the agent there")
    func turnedOff() {
        let selection = ModelSelection(provider: .cliProxy, model: "gpt-5.4")
        let alone     = carrying(["gpt-5.4", "o3"], offered: [.antigravity], selection: selection)
        #expect(alone.rail == [.codex, .antigravity] && alone.provider == .codex)
        #expect(models(of: .codex, in: alone) == ["cliProxy:gpt-5.4"] && alone.isUnconnected(.codex))
        let beside = carrying(["gpt-5.4", "o3"], offered: [.codex], selection: selection)
        #expect(beside.rail == [.codex] && !beside.isConnected && !beside.isUnconnected(.codex))
    }

    @Test("A search shows each model once, and says which go through CLIProxyAPI", arguments: ["gpt", "codex", "cliproxy", "opus"])
    func searchesCarried(text: String) {
        var browser = carrying(["claude-opus-4-6", "gpt-5.4", "grok-4"], offered: [.codex, .cliProxy])
        browser.search(text)
        let rows     = browser.rows
        let expected = switch text {
            case "gpt"     : ["codex:gpt-5.4", "codex:gpt-5.4-mini", "cliProxy:gpt-5.4"]
            case "codex"   : ["codex:gpt-5.4", "codex:gpt-5.4-mini", "cliProxy:gpt-5.4"]
            case "cliproxy": ["cliProxy:gpt-5.4", "cliProxy:claude-opus-4-6", "cliProxy:grok-4"]
            default        : ["cliProxy:claude-opus-4-6"]
        }
        #expect(rows.map { "\($0.selection.provider.rawValue):\($0.selection.model)" } == expected)
        #expect(Set(rows.map(\.selection)).count == rows.count)
        // Those of another maker have a heading of their own.
        let headed = rows.indices.filter { browser.startsGroup(at: $0, in: rows) }
        #expect(headed == (text == "cliproxy" ? [0, 1, 2] : text == "opus" ? [0] : [0, 2]))
        #expect(browser.highlighted == 0)
        #expect(browser.press(.down) == .handled && browser.press(.enter) == .choose(rows[min(1, rows.count - 1)]))
    }

    @Test("Return chooses nothing CLIProxyAPI carries while the agent's own models are on their way")
    func waitsForItsOwn() {
        let saved   = ModelSelection(provider: .codex, model: "")
        let listed  = carrying(["gpt-5.4"], offered: [.codex, .cliProxy], selection: saved)
        var waiting = listed.waiting(on: [.codex])
        #expect(models(of: .codex, in: waiting) == ["cliProxy:gpt-5.4"])
        #expect(waiting.highlighted == nil && waiting.press(.enter) == .handled)
        #expect(waiting.relisted(waiting).highlighted == nil)
        let after = waiting.relisted(listed)
        #expect(after.highlighted.map { after.rows[$0].selection.provider } == .codex)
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
