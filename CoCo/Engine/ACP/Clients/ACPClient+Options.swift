import Foundation

/// Reads the models and efforts an agent offers, in the shapes agents tell them.
extension ACPClient {

    /// The efforts told beside the models are those of the model in use. The others get the same, unless `variants` tell
    /// them apart.
    static func parseSessionOptions(
        from json               : JSONValue,
        advertisesDynamicOptions: Bool,
        fallback                : ProviderSessionOptions? = nil,
        variants                : AntigravityModelVariants? = nil
    ) -> ProviderSessionOptions? {
        var modelID         : String?
        var reasoningEffort : ReasoningEffort?
        var models          : [ModelInfo] = []
        var sawModelsField  = false
        var sessionEfforts  : [ReasoningEffort] = []
        var sawAnyOptionData = false

        // Top-level model / effort fields
        if let rawModel = trimmedNonEmpty(json["currentModelId"]?.stringValue)
            ?? trimmedNonEmpty(json["modelId"]?.stringValue)
            ?? trimmedNonEmpty(json["model"]?.stringValue) {
            modelID = rawModel
            sawAnyOptionData = true
        }
        if let effort = parseEffort(json["reasoningEffort"]?.stringValue ?? json["effort"]?.stringValue) {
            reasoningEffort = effort
            sawAnyOptionData = true
        }

        // `models` field (object or array)
        if let modelsNode = json["models"] {
            sawAnyOptionData = true
            switch modelsNode {
            case .object:
                if modelID == nil,
                   let rawModel = trimmedNonEmpty(modelsNode["currentModelId"]?.stringValue)
                    ?? trimmedNonEmpty(modelsNode["modelId"]?.stringValue) {
                    modelID = rawModel
                }
                if let array = modelsNode["availableModels"]?.arrayValue ?? modelsNode["models"]?.arrayValue {
                    models = parseModelList(array)
                    sawModelsField = true
                }
            case .array(let array):
                models = parseModelList(array)
                sawModelsField = true
            default:
                break
            }
        }

        // `options` field (object or ACP config option array)
        if let optionsNode = json["options"] {
            sawAnyOptionData = true
            switch optionsNode {
            case .object:
                if modelID == nil,
                   let rawModel = trimmedNonEmpty(optionsNode["currentModelId"]?.stringValue)
                    ?? trimmedNonEmpty(optionsNode["modelId"]?.stringValue)
                    ?? trimmedNonEmpty(optionsNode["model"]?.stringValue) {
                    modelID = rawModel
                }
                if reasoningEffort == nil,
                   let effort = parseEffort(optionsNode["reasoningEffort"]?.stringValue ?? optionsNode["effort"]?.stringValue) {
                    reasoningEffort = effort
                }
                if let array = optionsNode["availableModels"]?.arrayValue ?? optionsNode["models"]?.arrayValue {
                    models = parseModelList(array)
                    sawModelsField = true
                }
                if let effortArray = optionsNode["efforts"]?.arrayValue ?? optionsNode["reasoningEfforts"]?.arrayValue {
                    sessionEfforts = parseEffortList(effortArray)
                }
            case .array(let descriptors):
                let parsed = parseConfigOptionDescriptors(descriptors)
                if modelID == nil { modelID = parsed.modelID }
                if reasoningEffort == nil { reasoningEffort = parsed.reasoningEffort }
                if parsed.sawModels {
                    models = parsed.models
                    sawModelsField = true
                }
                if !parsed.efforts.isEmpty {
                    sessionEfforts = parsed.efforts
                }
            default:
                break
            }
        }

        // `configOptions` field (ACP config option array)
        if let descriptors = json["configOptions"]?.arrayValue {
            sawAnyOptionData = true
            let parsed = parseConfigOptionDescriptors(descriptors)
            if modelID == nil { modelID = parsed.modelID }
            if reasoningEffort == nil { reasoningEffort = parsed.reasoningEffort }
            if parsed.sawModels {
                models = parsed.models
                sawModelsField = true
            }
            if !parsed.efforts.isEmpty {
                sessionEfforts = parsed.efforts
            }
        }

        guard sawAnyOptionData else { return nil }

        let currentID   = modelID ?? fallback?.modelID
        let knownModels = sawModelsField ? models : (fallback?.availableModels ?? [])
        let tellsApart  = variants.map { told in knownModels.contains { !told.efforts(of: $0.id).isEmpty } } ?? false

        /// A model that is new to the list has none until it is in use and tells its own, which are then kept.
        func efforts(of model: ModelInfo) -> [ReasoningEffort] {
            guard tellsApart, let variants, model.id != currentID else { return sessionEfforts }

            let listed = variants.efforts(of: model.id)
            return listed.isEmpty ? fallback?.availableModels.first { $0.id == model.id }?.efforts ?? [] : listed
        }
        let resolvedModels = knownModels.map { model in
            guard model.efforts.isEmpty else { return model }
            return ModelInfo(
                id           : model.id,
                title        : model.title,
                efforts      : efforts(of: model),
                defaultEffort: model.defaultEffort,
                contextWindow: model.contextWindow,
                isDeprecated : model.isDeprecated
            )
        }

        return ProviderSessionOptions(
            modelID                 : currentID,
            reasoningEffort         : reasoningEffort ?? fallback?.reasoningEffort,
            availableModels         : resolvedModels,
            advertisesDynamicOptions: advertisesDynamicOptions
        )
    }

    private static func parseModelList(_ array: [JSONValue]) -> [ModelInfo] {
        var result: [ModelInfo] = []
        var seenIDs: Set<String> = []
        for entry in array {
            guard let id = trimmedNonEmpty(entry["modelId"]?.stringValue ?? entry["id"]?.stringValue),
                  seenIDs.insert(id).inserted else {
                continue
            }
            let title = trimmedNonEmpty(
                entry["name"]?.stringValue
                    ?? entry["title"]?.stringValue
                    ?? entry["label"]?.stringValue
            ) ?? id
            let efforts = parseEffortList(
                entry["efforts"]?.arrayValue
                    ?? entry["reasoningEfforts"]?.arrayValue
                    ?? entry["supportedEfforts"]?.arrayValue
                    ?? []
            )
            let defaultEffort = parseEffort(
                entry["defaultEffort"]?.stringValue
                    ?? entry["default_effort"]?.stringValue
            )
            let rawContext = entry["contextWindow"]?.intValue
                ?? entry["context_window"]?.intValue
                ?? entry["maxContextTokens"]?.intValue
            let contextWindow = rawContext.flatMap { $0 > 0 ? $0 : nil }
            let isDeprecated = entry["isDeprecated"]?.boolValue
                ?? entry["deprecated"]?.boolValue
                ?? false

            result.append(
                ModelInfo(
                    id           : id,
                    title        : title,
                    efforts      : efforts,
                    defaultEffort: defaultEffort,
                    contextWindow: contextWindow,
                    isDeprecated : isDeprecated
                )
            )
        }
        return result
    }

    private static func parseConfigOptionDescriptors(
        _ descriptors: [JSONValue]
    ) -> (modelID: String?, reasoningEffort: ReasoningEffort?, models: [ModelInfo], sawModels: Bool, efforts: [ReasoningEffort]) {
        var modelID        : String?
        var reasoningEffort: ReasoningEffort?
        var models         : [ModelInfo] = []
        var sawModels      = false
        var efforts        : [ReasoningEffort] = []

        for descriptor in descriptors {
            let category = (descriptor["category"]?.stringValue ?? "").lowercased()
            let id       = (descriptor["id"]?.stringValue ?? "").lowercased()
            let current  = trimmedNonEmpty(descriptor["currentValue"]?.stringValue)

            if category == "model" || id == "model" {
                if let current { modelID = current }
                if let rawOptions = descriptor["options"]?.arrayValue {
                    models = parseOptionModels(flattenConfigOptions(rawOptions))
                    sawModels = true
                }
            } else if category == "thought_level"
                || id == "thought_level"
                || id == "reasoning_effort"
                || id == "effort" {
                if let effort = parseEffort(current) {
                    reasoningEffort = effort
                }
                if let rawOptions = descriptor["options"]?.arrayValue {
                    let values = flattenConfigOptions(rawOptions).compactMap { entry -> ReasoningEffort? in
                        parseEffort(entry["value"]?.stringValue ?? entry["id"]?.stringValue)
                    }
                    efforts = deduplicateEfforts(values)
                }
            }
        }
        return (modelID, reasoningEffort, models, sawModels, efforts)
    }

    private static func flattenConfigOptions(_ array: [JSONValue]) -> [JSONValue] {
        var flattened: [JSONValue] = []
        for entry in array {
            if let nested = entry["options"]?.arrayValue {
                flattened.append(contentsOf: nested)
            } else {
                flattened.append(entry)
            }
        }
        return flattened
    }

    private static func parseOptionModels(_ array: [JSONValue]) -> [ModelInfo] {
        var result: [ModelInfo] = []
        var seenIDs: Set<String> = []
        for entry in array {
            guard let id = trimmedNonEmpty(
                entry["value"]?.stringValue
                    ?? entry["modelId"]?.stringValue
                    ?? entry["id"]?.stringValue
            ),
                  seenIDs.insert(id).inserted else {
                continue
            }
            let title = trimmedNonEmpty(
                entry["name"]?.stringValue
                    ?? entry["label"]?.stringValue
                    ?? entry["title"]?.stringValue
            ) ?? id
            result.append(ModelInfo(id: id, title: title, efforts: []))
        }
        return result
    }

    private static func parseEffortList(_ array: [JSONValue]) -> [ReasoningEffort] {
        let parsed = array.compactMap { entry -> ReasoningEffort? in
            parseEffort(entry.stringValue ?? entry["value"]?.stringValue ?? entry["id"]?.stringValue)
        }
        return deduplicateEfforts(parsed)
    }

    private static func deduplicateEfforts(_ values: [ReasoningEffort]) -> [ReasoningEffort] {
        var result: [ReasoningEffort] = []
        var seen: Set<ReasoningEffort> = []
        for value in values where seen.insert(value).inserted {
            result.append(value)
        }
        return result
    }

    private static func parseEffort(_ raw: String?) -> ReasoningEffort? {
        guard let trimmed = trimmedNonEmpty(raw) else { return nil }
        // One CoCo does not know keeps the agent's own spelling, by which it is asked for.
        return ReasoningEffort.presets.first { $0.rawValue == trimmed.lowercased() } ?? ReasoningEffort(rawValue: trimmed)
    }

    private static func trimmedNonEmpty(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
