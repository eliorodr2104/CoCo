import Foundation
import Testing
@testable import CoCo

@Suite("Model catalog visibility")
struct ModelCatalogVisibilityTests {

    @Test("Enables and disables providers and models")
    func providersAndModels() {
        var visibility = ModelCatalogVisibility()
        visibility.setProvider(.codex, enabled: false)
        #expect(!visibility.isProviderEnabled(.codex))
        visibility.setProvider(.codex, enabled: true)
        #expect(visibility.isProviderEnabled(.codex))

        visibility.setModel("gpt-5.4", for: .codex, enabled: false)
        #expect(!visibility.isModelEnabled("gpt-5.4", for: .codex))
        visibility.setModel("gpt-5.4", for: .codex, enabled: true)
        #expect(visibility.isModelEnabled("gpt-5.4", for: .codex))
    }

    @Test("The empty model identifier is always enabled and cannot be disabled")
    func emptyModelIdentifier() {
        var visibility = ModelCatalogVisibility()
        visibility.setModel("", for: .codex, enabled: false)
        #expect(visibility.isModelEnabled("", for: .codex))
        #expect(visibility.isEmpty)
    }

    @Test("Canonicalization removes empty provider keys and model sets")
    func canonicalization() {
        let empty = ModelCatalogVisibility(
            disabledProviders: [],
            disabledModels: ["": ["x"], "codex": [], "claudeCode": ["", ""]]
        )
        #expect(empty.isEmpty)
        #expect(empty == ModelCatalogVisibility())

        var visibility = ModelCatalogVisibility(disabledModels: ["codex": ["gpt-5.4"]])
        visibility.setModel("gpt-5.4", for: .codex, enabled: true)
        #expect(visibility.isEmpty)
        #expect(visibility == ModelCatalogVisibility())
    }

    @Test("Filters models and enables all models")
    func filtering() {
        var visibility = ModelCatalogVisibility()
        visibility.setModel("hidden", for: .codex, enabled: false)
        let models = [ModelInfo(id: "", title: "Any", efforts: []), ModelInfo(id: "hidden", efforts: []), ModelInfo(id: "shown", efforts: [])]
        #expect(visibility.filterModels(models, for: .codex).map(\.id) == ["", "shown"])
        visibility.enableAllModels(for: .codex)
        #expect(visibility.filterModels(models, for: .codex).map(\.id) == models.map(\.id))
    }

    @Test("Visibility JSON is deterministic and round trips")
    func jsonRoundTrip() throws {
        let value = ModelCatalogVisibility(
            disabledProviders: [.claudeCode, .codex],
            disabledModels: ["codex": ["z", "a"], "claudeCode": ["opus"]]
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(value)
        #expect(String(decoding: data, as: UTF8.self) == #"{"disabledModels":{"claudeCode":["opus"],"codex":["a","z"]},"disabledProviders":["claudeCode","codex"]}"#)
        #expect(try JSONDecoder().decode(ModelCatalogVisibility.self, from: data) == value)
    }

    @Test("App preferences preserve visibility and decode legacy JSON")
    func appPreferencesRoundTripAndLegacy() throws {
        var preferences = AppPreferences()
        preferences.showsUsageOnNewChat = true
        preferences.modelVisibility.setProvider(.codex, enabled: false)
        let data = try JSONEncoder().encode(preferences)
        #expect(try JSONDecoder().decode(AppPreferences.self, from: data) == preferences)

        let legacy = Data(#"{"showsUsageOnNewChat":true,"diffLayout":"sideBySide"}"#.utf8)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: legacy)
        #expect(decoded.showsUsageOnNewChat)
        #expect(decoded.diffLayout == .sideBySide)
        #expect(decoded.modelVisibility.isEmpty)
    }
}
