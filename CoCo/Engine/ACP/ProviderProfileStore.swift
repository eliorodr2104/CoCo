import Foundation

/// Persists validated provider launch profile overrides atomically as JSON (`COCO-002`).
actor ProviderProfileStore {

    private let fileURL: URL?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(fileURL: URL? = CoCoAppSupport.fileURL(named: "provider-profiles.json")) {
        self.fileURL = fileURL
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func loadOverrides() -> [ModelProvider: ACPAgentProfile] {
        guard let fileURL,
              let data = try? Data(contentsOf: fileURL),
              let list = try? decoder.decode([ACPAgentProfile].self, from: data) else {
            return [:]
        }
        var mapped: [ModelProvider: ACPAgentProfile] = [:]
        for profile in list {
            mapped[profile.provider] = profile
        }
        return mapped
    }

    func saveOverrides(_ overrides: [ModelProvider: ACPAgentProfile]) throws {
        guard let fileURL else { return }

        let ordered = ModelProvider.allCases.compactMap { overrides[$0] }
        try CoCoAppSupport.ensureParentDirectory(for: fileURL)
        let data = try encoder.encode(ordered)
        try data.write(to: fileURL, options: .atomic)
    }
}
