import Foundation

/// Providers and models hidden from the model picker.
nonisolated struct ModelCatalogVisibility: Sendable, Hashable, Codable {

    var disabledProviders: Set<ModelProvider>
    var disabledModels: [String: Set<String>]

    init(
        disabledProviders: Set<ModelProvider> = [],
        disabledModels: [String: Set<String>] = [:]
    ) {
        self.disabledProviders = disabledProviders
        self.disabledModels = Self.sanitized(disabledModels)
    }

    private static func sanitized(_ values: [String: Set<String>]) -> [String: Set<String>] {
        values.reduce(into: [:]) { result, entry in
            let models = entry.value.filter { !$0.isEmpty }
            if !entry.key.isEmpty, !models.isEmpty {
                result[entry.key] = models
            }
        }
    }

    func isProviderEnabled(_ provider: ModelProvider) -> Bool {
        !disabledProviders.contains(provider)
    }

    mutating func setProvider(_ provider: ModelProvider, enabled: Bool) {
        if enabled {
            disabledProviders.remove(provider)
        } else {
            disabledProviders.insert(provider)
        }
    }

    func isModelEnabled(_ modelID: String, for provider: ModelProvider) -> Bool {
        modelID.isEmpty || !disabledModels[provider.rawValue, default: []].contains(modelID)
    }

    mutating func setModel(_ modelID: String, for provider: ModelProvider, enabled: Bool) {
        guard !modelID.isEmpty else { return }
        var models = disabledModels[provider.rawValue, default: []]
        if enabled {
            models.remove(modelID)
        } else {
            models.insert(modelID)
        }
        if models.isEmpty {
            disabledModels.removeValue(forKey: provider.rawValue)
        } else {
            disabledModels[provider.rawValue] = models
        }
    }

    func disabledModelIDs(for provider: ModelProvider) -> Set<String> {
        disabledModels[provider.rawValue] ?? []
    }

    func hasDisabledModels(for provider: ModelProvider) -> Bool {
        !disabledModelIDs(for: provider).isEmpty
    }

    func filterModels(_ models: [ModelInfo], for provider: ModelProvider) -> [ModelInfo] {
        models.filter { isModelEnabled($0.id, for: provider) }
    }

    mutating func enableAllModels(for provider: ModelProvider) {
        disabledModels.removeValue(forKey: provider.rawValue)
    }

    var isEmpty: Bool {
        disabledProviders.isEmpty && disabledModels.isEmpty
    }

    private enum CodingKeys: String, CodingKey {
        case disabledProviders
        case disabledModels
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let providers = try values.decodeIfPresent(Set<ModelProvider>.self, forKey: .disabledProviders) ?? []
        var models: [String: Set<String>] = [:]
        if values.contains(.disabledModels), try !values.decodeNil(forKey: .disabledModels) {
            let modelValues = try values.nestedContainer(keyedBy: DynamicCodingKey.self, forKey: .disabledModels)
            for key in modelValues.allKeys {
                models[key.stringValue] = try modelValues.decodeIfPresent(Set<String>.self, forKey: key) ?? []
            }
        }
        self.init(disabledProviders: providers, disabledModels: models)
    }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(disabledProviders.sorted { $0.rawValue < $1.rawValue }, forKey: .disabledProviders)
        var modelValues = values.nestedContainer(keyedBy: DynamicCodingKey.self, forKey: .disabledModels)
        for (key, models) in disabledModels.sorted(by: { $0.key < $1.key }) {
            try modelValues.encode(models.sorted(), forKey: DynamicCodingKey(rawKey: key))
        }
    }

    private struct DynamicCodingKey: CodingKey {
        let stringValue: String
        let intValue: Int? = nil

        init(rawKey: String) {
            self.stringValue = rawKey
        }

        init?(stringValue: String) {
            self.stringValue = stringValue
        }

        init?(intValue: Int) {
            return nil
        }
    }
}
