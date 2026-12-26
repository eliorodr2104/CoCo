import Foundation

/// ComposerModelChoice builds the offered provider/model menu data and computes effort transitions.
nonisolated enum ComposerModelChoice {

    /// Item represents one selectable model row inside the picker menu or popover.
    struct Item: Equatable, Sendable {

        let title    : String
        let selection: ModelSelection
        let isCurrent: Bool
        var detail   : String? = nil
        /// There is an effort left to choose once the model is.
        var hasEfforts: Bool = false
    }

    /// Provider groups the selectable models belonging to a secondary provider.
    struct Provider: Equatable, Sendable {

        let provider: ModelProvider
        let models  : [Item]
    }

    /// Menu contains the active provider's models, the active model's effort levels, and other providers.
    struct Menu: Equatable, Sendable {

        let models     : [Item]
        let efforts    : [ReasoningEffort]
        let others     : [Provider]
        let isConnected: Bool
    }

    /// Formats a compact context-window caption when supplied by the provider catalogue.
    static func detail(of model: ModelInfo) -> String? {
        guard let window = model.contextWindow, window > 0 else { return nil }

        let tokens = window.formatted(
            .number
                .notation(.compactName)
                .locale(Locale(identifier: "en_US"))
        )
        return "\(tokens) context"
    }

    /// What Claude calls the model it takes when it is told none.
    private static let defaultModelID = "default"

    /// Builds the complete menu content for `current`, keeping disconnected providers visible with only their active model.
    static func menu(
        for current: ModelSelection,
        offered    : [ModelProvider],
        catalogue  : (ModelProvider) -> [ModelInfo]?
    ) -> Menu {
        func models(of provider: ModelProvider) -> [ModelInfo] {
            let known = provider.defaultModels.map { modelID in
                entry(
                    for: modelID,
                    of : provider
                )
            }
            guard let listed = catalogue(provider) else { return known }
            // Leaving the choice to the agent stays possible once it told its models.
            guard APIProfileKind(provider: provider) == nil, !listed.isEmpty, let own = known.first, own.id.isEmpty,
                  !listed.contains(where: { $0.id.isEmpty || $0.id == defaultModelID }) else { return listed }

            return [own] + listed
        }

        let isConnected = offered.contains(current.provider)
        var ownModels   = models(of: current.provider)
        let currentID   = current.model.isEmpty && ownModels.contains { $0.id == defaultModelID } && !ownModels.contains { $0.id.isEmpty }
            ? defaultModelID
            : current.model

        if !isConnected {
            ownModels = ownModels.filter { $0.id == currentID }
        }
        if !ownModels.contains(where: { $0.id == currentID }) {
            ownModels.insert(
                entry(
                    for: current.model,
                    of : current.provider
                ),
                at: 0
            )
        }

        let otherProviders = providers(
            offered: offered,
            current: current.provider
        ).filter { $0 != current.provider }

        return Menu(
            models     : ownModels.map { model in
                Item(
                    title    : model.title,
                    selection: selection(
                        choosing: model,
                        of      : current.provider,
                        from    : current
                    ),
                    isCurrent: model.id == currentID,
                    detail   : detail(of: model),
                    hasEfforts: !model.efforts.isEmpty
                )
            },
            efforts    : ownModels.first { $0.id == currentID }?.efforts ?? [],
            others     : otherProviders.map { provider in
                Provider(
                    provider: provider,
                    models  : models(of: provider).map { model in
                        Item(
                            title    : model.title,
                            selection: selection(
                                choosing: model,
                                of      : provider,
                                from    : current
                            ),
                            isCurrent: false,
                            detail   : detail(of: model),
                            hasEfforts: !model.efforts.isEmpty
                        )
                    }
                )
            },
            isConnected: isConnected
        )
    }

    /// Returns offered providers in order, prepending `current` when it is not currently connected.
    static func providers(
        offered: [ModelProvider],
        current: ModelProvider?
    ) -> [ModelProvider] {
        var shown = offered
        if let current, !offered.contains(current) {
            shown.insert(
                current,
                at: 0
            )
        }
        return shown
    }

    /// Computes the next selection while preserving compatible effort and the permission mode within the same provider.
    static func selection(
        choosing model: ModelInfo,
        of provider   : ModelProvider,
        from current  : ModelSelection
    ) -> ModelSelection {
        let takesEffort = model.efforts.isEmpty || model.efforts.contains(current.effort)
        let keepsEffort = provider == current.provider && takesEffort
        return ModelSelection(
            provider      : provider,
            model         : model.id,
            effort        : keepsEffort ? current.effort : model.startingEffort,
            // Another agent has modes of its own, and begins in the one that asks.
            permissionMode: provider == current.provider ? current.permissionMode : nil
        )
    }

    private static func entry(
        for id     : String,
        of provider: ModelProvider
    ) -> ModelInfo {
        ModelInfo(
            id     : id,
            efforts: ModelSelection.supportedEfforts(
                provider: provider,
                model   : id
            )
        )
    }
}
