import Foundation

/// ComposerModelBrowser stores the model popover's provider rail, search query, and keyboard focus state.
nonisolated struct ComposerModelBrowser: Equatable, Sendable {

    /// Region identifies whether vertical arrow keys navigate the provider rail or model rows.
    enum Region: Equatable, Sendable {

        case rail
        case list
    }

    /// Key lists the keyboard actions handled by the browser instead of the search field.
    enum Key: Equatable, Sendable {

        case up
        case down
        case left
        case right
        case tab
        case enter
    }

    /// Outcome describes how the popover should react after processing a key press.
    enum Outcome: Equatable, Sendable {

        case handled
        case ignored
        case choose(ComposerModelChoice.Item)
    }

    /// Sources bundles the immutable snapshot used to construct the browser off the main actor.
    struct Sources: Equatable, Sendable {

        let selection      : ModelSelection
        let offered        : [ModelProvider]
        let catalogues     : [ModelProvider: [ModelInfo]]
        var waiting        : [ModelProvider] = []
        var activeSelection: ModelSelection? = nil
        var errors         : [ModelProvider: String] = [:]
        var hasDisabledModels: [ModelProvider: Bool] = [:]
    }

    let menu   : ComposerModelChoice.Menu
    let rail   : [ModelProvider]
    let current: ModelProvider

    var waiting: [ModelProvider] = []
    var hasDisabledModels: [ModelProvider: Bool] = [:]

    private(set) var provider   : ModelProvider
    private(set) var query      : String = ""
    private(set) var region     : Region = .list
    private(set) var highlighted: Int?

    init(
        for current: ModelSelection,
        offered    : [ModelProvider],
        catalogue  : (ModelProvider) -> [ModelInfo]?
    ) {
        self.menu        = ComposerModelChoice.menu(
            for      : current,
            offered  : offered,
            catalogue: catalogue
        )
        self.rail        = ComposerModelChoice.providers(
            offered: offered,
            current: current.provider
        )
        self.current     = current.provider
        self.provider    = current.provider
        self.highlighted = startingHighlight
    }

    /// Builds a browser snapshot off the main actor so opening the popover never stalls typing.
    @concurrent
    static func listing(_ sources: Sources) async -> ComposerModelBrowser {
        ComposerModelBrowser(
            for      : sources.selection,
            offered  : sources.offered,
            catalogue: { provider in
                sources.catalogues[provider]
            }
        )
        .waiting(on: sources.waiting)
        .withDisabledModels(sources.hasDisabledModels)
    }

    var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var isConnected: Bool {
        menu.isConnected
    }

    var hasNothingUsable: Bool {
        !menu.isConnected && menu.others.isEmpty
    }

    var rows: [ComposerModelChoice.Item] {
        guard isSearching else {
            return models(of: provider)
        }

        let needle = query.trimmingCharacters(in: .whitespaces)
        return rail.flatMap { candidateProvider in
            models(of: candidateProvider).filter { item in
                item.title.localizedStandardContains(needle)
                    || candidateProvider.title.localizedStandardContains(needle)
            }
        }
    }

    private var startingHighlight: Int? {
        let visibleRows = rows
        return visibleRows.firstIndex(where: \.isCurrent)
            ?? (visibleRows.isEmpty ? nil : 0)
    }

    /// Returns a copy marking `providers` as awaiting catalogue results.
    func waiting(on providers: [ModelProvider]) -> ComposerModelBrowser {
        var copy         = self
        copy.waiting     = providers
        copy.highlighted = copy.startingHighlight
        return copy
    }

    private func withDisabledModels(_ values: [ModelProvider: Bool]) -> ComposerModelBrowser {
        var copy = self
        copy.hasDisabledModels = values
        return copy
    }

    /// Returns the displayed models for `provider`, or empty while its catalogue is loading.
    func models(of provider: ModelProvider) -> [ComposerModelChoice.Item] {
        guard !waiting.contains(provider) else { return [] }

        return provider == current
            ? menu.models
            : menu.others.first { $0.provider == provider }?.models ?? []
    }

    /// Selects a provider in the rail, clears any active search, and resets the row highlight.
    mutating func show(_ next: ModelProvider) {
        guard rail.contains(next) else { return }

        provider    = next
        query       = ""
        highlighted = startingHighlight
    }

    /// Updates the search text across all rail providers and highlights the first matching row.
    mutating func search(_ text: String) {
        query       = text
        region      = .list
        highlighted = isSearching ? (rows.isEmpty ? nil : 0) : startingHighlight
    }

    /// Moves the single row highlight to `index`, as when the pointer rests on that row.
    mutating func highlight(_ index: Int) {
        guard rows.indices.contains(index) else { return }

        region      = .list
        highlighted = index
    }

    /// Reapplies the current provider, search query, and focus onto a refreshed catalogue listing.
    func relisted(_ fresh: ComposerModelBrowser) -> ComposerModelBrowser {
        var copy = fresh
        if fresh.rail.contains(provider) {
            copy.provider = provider
        }
        copy.hasDisabledModels = fresh.hasDisabledModels
        copy.query  = query
        copy.region = region
        let count   = copy.rows.count
        copy.highlighted = count == 0
            ? nil
            : min(highlighted ?? copy.startingHighlight ?? 0, count - 1)
        return copy
    }

    /// Processes a navigation or confirmation key and returns the resulting action.
    mutating func press(_ key: Key) -> Outcome {
        switch key {
            case .up, .down:
                let step = key == .up ? -1 : 1
                if region == .rail {
                    guard let index = rail.firstIndex(of: provider) else { return .handled }

                    let target = rail[min(max(index + step, 0), rail.count - 1)]
                    if target != provider {
                        show(target)
                    }
                    region = .rail
                } else if !rows.isEmpty {
                    let lastIndex = rows.count - 1
                    highlighted   = highlighted.map { index in
                        min(max(index + step, 0), lastIndex)
                    } ?? (step > 0 ? 0 : lastIndex)
                }
                return .handled

            case .left, .right:
                guard !isSearching else { return .ignored }

                region = key == .left ? .rail : .list
                return .handled

            case .tab:
                if !isSearching {
                    region = region == .rail ? .list : .rail
                }
                return .handled

            case .enter:
                if region == .rail {
                    region = .list
                    return .handled
                }
                guard let highlighted, rows.indices.contains(highlighted) else { return .handled }

                return .choose(rows[highlighted])
        }
    }
}
