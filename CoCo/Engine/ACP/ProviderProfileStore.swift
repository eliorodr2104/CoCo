import Foundation

/// Persists validated provider launch profile overrides atomically as JSON (`COCO-002`).
actor ProviderProfileStore {

    private var file: PreservedJSONFile

    init(fileURL: URL? = CoCoAppSupport.fileURL(named: "provider-profiles.json")) {
        self.file = PreservedJSONFile(url: fileURL)
    }

    func loadOverrides() -> [ModelProvider: ACPAgentProfile] {
        let list = file.read([ACPAgentProfile].self) ?? []
        return Dictionary(list.map { ($0.provider, $0) }) { _, last in last }
    }

    func saveOverrides(_ overrides: [ModelProvider: ACPAgentProfile]) throws(PreservedJSONFileError) {
        try file.write(ModelProvider.allCases.compactMap { overrides[$0] })
    }
}
