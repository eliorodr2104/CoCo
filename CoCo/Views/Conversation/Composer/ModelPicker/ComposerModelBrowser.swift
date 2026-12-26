import Foundation

/// ComposerModelBrowser stores the model popover's provider rail, search query, and keyboard focus state across its
/// three columns.
nonisolated struct ComposerModelBrowser: Equatable, Sendable {

    /// Region identifies the column that vertical arrow keys navigate.
    enum Region: Equatable, Sendable {

        case rail
        case list
        case efforts
    }

    /// Key lists the keyboard actions handled by the browser instead of the search field.
    enum Key: Equatable, Sendable {

        case up
        case down
        case left
        case right
        case tab
        case backtab
        case enter
        case space
    }

    /// Outcome describes how the popover should react after processing a key press.
    enum Outcome: Equatable, Sendable {

        case handled
        case ignored
        case choose(ComposerModelChoice.Item)
        case setEffort(ReasoningEffort)
    }

    /// Sources bundles the immutable snapshot used to construct the browser off the main actor.
    struct Sources: Equatable, Sendable {

        let selection      : ModelSelection
        let offered        : [ModelProvider]
        let catalogues     : [ModelProvider: [ModelInfo]]
        var waiting        : [ModelProvider] = []
        var activeSelection: ModelSelection? = nil
        var errors         : [ModelProvider: String] = [:]
    }

    let menu   : ComposerModelChoice.Menu
    let rail   : [ModelProvider]
    let current: ModelProvider
    /// The effort that is chosen, whether or not the model takes it.
    let effort : ReasoningEffort

    var waiting: [ModelProvider] = []

    private(set) var provider   : ModelProvider
    private(set) var query      : String = ""
    private(set) var region     : Region = .list
    private(set) var highlighted: Int?
    /// Where the arrow keys or the pointer are among `efforts`.
    private(set) var highlightedEffort: ReasoningEffort?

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
        self.effort      = current.effort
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

    /// The levels of effort of the chosen model. None while its list is not the one shown: beside other models they would
    /// seem to be theirs.
    var efforts: [ReasoningEffort] {
        provider == current && !isSearching ? menu.efforts : []
    }

    private var regions: [Region] {
        efforts.isEmpty ? [.rail, .list] : [.rail, .list, .efforts]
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
        if !regions.contains(region) { region = .list }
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

    /// Moves the highlight to a level of effort, as when the pointer rests on it.
    mutating func highlight(_ level: ReasoningEffort) {
        guard efforts.contains(level) else { return }

        region            = .efforts
        highlightedEffort = level
    }

    private var startingEffort: ReasoningEffort? {
        efforts.contains(effort) ? effort : efforts.first
    }

    private mutating func enter(_ next: Region) {
        guard next != region else { return }

        region = next
        if next == .efforts { highlightedEffort = startingEffort }
    }

    /// Reapplies the current provider, search query, and focus onto a refreshed catalogue listing.
    func relisted(_ fresh: ComposerModelBrowser) -> ComposerModelBrowser {
        var copy = fresh
        if fresh.rail.contains(provider) {
            copy.provider = provider
        }
        copy.query  = query
        copy.region = copy.regions.contains(region) ? region : .list
        // On the model it was on, wherever that is now.
        let visible = rows
        let held    = highlighted.flatMap { visible.indices.contains($0) ? visible[$0].selection : nil }
        let listed  = copy.rows
        copy.highlighted = listed.isEmpty
            ? nil
            : listed.firstIndex { $0.selection.provider == held?.provider && $0.selection.model == held?.model }
                ?? min(highlighted ?? copy.startingHighlight ?? 0, listed.count - 1)
        copy.highlightedEffort = highlightedEffort.flatMap { copy.efforts.contains($0) ? $0 : nil } ?? copy.startingEffort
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
                } else if region == .efforts {
                    guard let index = efforts.firstIndex(where: { $0 == highlightedEffort }) else {
                        highlightedEffort = startingEffort
                        return .handled
                    }

                    highlightedEffort = efforts[min(max(index + step, 0), efforts.count - 1)]
                } else if !rows.isEmpty {
                    let lastIndex = rows.count - 1
                    highlighted   = highlighted.map { index in
                        min(max(index + step, 0), lastIndex)
                    } ?? (step > 0 ? 0 : lastIndex)
                }
                return .handled

            case .left, .right:
                guard !isSearching else { return .ignored }

                let index = regions.firstIndex(of: region) ?? 0
                enter(regions[min(max(index + (key == .left ? -1 : 1), 0), regions.count - 1)])
                return .handled

            case .tab, .backtab:
                if !isSearching {
                    let index = regions.firstIndex(of: region) ?? 0
                    enter(regions[(index + (key == .tab ? 1 : regions.count - 1)) % regions.count])
                }
                return .handled

            // Elsewhere it is a character of the search.
            case .space where region != .efforts:
                return .ignored

            case .enter, .space:
                if region == .rail {
                    region = .list
                    return .handled
                }
                if region == .efforts {
                    return highlightedEffort.map(Outcome.setEffort) ?? .handled
                }
                guard let highlighted, rows.indices.contains(highlighted) else { return .handled }

                return .choose(rows[highlighted])
        }
    }
}
