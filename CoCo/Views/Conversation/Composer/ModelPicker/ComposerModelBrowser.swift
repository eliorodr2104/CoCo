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

    /// ListState is what there is to say about the models a provider told.
    enum ListState: Equatable, Sendable {

        case loading
        case failed(String)
        case empty(String)
        case listed
    }

    /// Sources bundles the immutable snapshot used to construct the browser off the main actor.
    struct Sources: Equatable, Sendable {

        let selection      : ModelSelection
        let offered        : [ModelProvider]
        let catalogues     : [ModelProvider: [ModelInfo]]
        var waiting        : [ModelProvider] = []
        var activeSelection: ModelSelection? = nil
        var errors         : [ModelProvider: String] = [:]
        /// The agents that were asked, and told of no model.
        var silent         : Set<ModelProvider> = []

        func state(of provider: ModelProvider) -> ListState {
            if waiting.contains(provider) { return .loading }
            if let error = errors[provider] { return .failed(error) }

            let known = catalogues[provider]?.map(\.id) ?? provider.defaultModels
            guard offered.contains(provider), silent.contains(provider) || known.allSatisfy(\.isEmpty) else { return .listed }

            return .empty(
                APIProfileKind(provider: provider) == nil
                    ? "No models reported. Try Reload or check sign-in in Settings."
                    : "No models listed yet. Test the connection in Settings."
            )
        }
    }

    let menu   : ComposerModelChoice.Menu
    /// The sections, each named after a provider. The models CLIProxyAPI carries are in those of their makers.
    let rail   : [ModelProvider]
    let current: ModelProvider
    /// The section the chosen model is in.
    let home   : ModelProvider
    /// The effort that is chosen, whether or not the model takes it.
    let effort : ReasoningEffort

    var waiting: [ModelProvider] = []

    /// The models of CLIProxyAPI by the section they are shown in.
    private let proxied: [ModelProvider: [ComposerModelChoice.Item]]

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
        let menu      = ComposerModelChoice.menu(
            for      : current,
            offered  : offered,
            catalogue: catalogue
        )
        let providers = ComposerModelChoice.providers(
            offered: offered,
            current: current.provider
        )
        let carried   = current.provider == .cliProxy
            ? menu.models
            : menu.others.first { $0.provider == .cliProxy }?.models ?? []
        let proxied   = Dictionary(grouping: carried) { item in
            CLIProxyModelFamily.section(of: item.selection.model, in: providers)
        }
        // CLIProxyAPI gives its place to the sections its models need, and keeps one for those that fit nowhere, or for
        // itself while it has none.
        let rail      = providers.flatMap { provider in
            provider != .cliProxy ? [provider] : ModelProvider.allCases.filter { section in
                section == .cliProxy
                    ? proxied.isEmpty || proxied[section] != nil
                    : proxied[section] != nil && !providers.contains(section)
            }
        }
        let section   = current.provider == .cliProxy
            ? CLIProxyModelFamily.section(of: current.model, in: providers)
            : current.provider
        let home      = rail.contains(section) ? section : rail.first { proxied[$0] != nil } ?? section

        self.menu        = menu
        self.rail        = rail
        self.current     = current.provider
        self.home        = home
        self.proxied     = proxied
        self.effort      = current.effort
        self.provider    = home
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

    /// The model of another section `efforts` are of: the highlighted one, or else the first. Nil in the section of the
    /// chosen model, whose efforts are shown there wherever the highlight is.
    var browsed: ComposerModelChoice.Item? {
        guard provider != home, showsEfforts else { return nil }

        let models = rows
        return highlighted.flatMap { models.indices.contains($0) ? models[$0] : nil } ?? models.first
    }

    /// The levels of effort of the chosen model in its own section, and of the `browsed` one in another.
    var efforts: [ReasoningEffort] {
        guard showsEfforts else { return [] }

        return provider == home ? menu.efforts : browsed?.efforts ?? []
    }

    /// A search goes over many models, and there is none to have efforts before the list is there.
    private var showsEfforts: Bool {
        !isSearching && !waiting.contains(provider)
    }

    /// What is chosen with `effort`: the `browsed` model with it, or else what is `chosen` already with another effort.
    func selection(
        taking effort: ReasoningEffort,
        from chosen  : ModelSelection
    ) -> ModelSelection {
        var next    = browsed?.selection ?? chosen
        next.effort = effort
        return next
    }

    private var regions: [Region] {
        efforts.isEmpty ? [.rail, .list] : [.rail, .list, .efforts]
    }

    var rows: [ComposerModelChoice.Item] {
        guard isSearching else {
            return models(of: provider)
        }

        let needle = query.trimmingCharacters(in: .whitespaces)
        return rail.flatMap { section in
            models(of: section).filter { item in
                [item.title, section.title, item.selection.provider.title].contains { $0.localizedStandardContains(needle) }
            }
        }
    }

    /// The section `item` is in.
    func section(of item: ComposerModelChoice.Item) -> ModelProvider {
        let provider = item.selection.provider
        // The sections there are lead to the same one as the providers they were made of.
        return provider == .cliProxy ? CLIProxyModelFamily.section(of: item.selection.model, in: rail) : provider
    }

    /// Whether a heading goes over the one of `rows` at `index`. The one of the section itself is there without rows too,
    /// except in a search.
    func startsGroup(
        at index: Int,
        in rows : [ComposerModelChoice.Item]
    ) -> Bool {
        let item = rows[index]
        guard isSearching || item.selection.provider != section(of: item) else { return false }
        guard index > 0 else { return true }

        let previous = rows[index - 1]
        return previous.selection.provider != item.selection.provider || section(of: previous) != section(of: item)
    }

    /// The provider a section is named after has a part in it, and not only the models CLIProxyAPI carries.
    func hasOwnPart(_ section: ModelProvider) -> Bool {
        let isOffered = section == current ? isConnected : menu.others.contains { $0.provider == section }
        return isOffered || proxied[section] == nil || models(of: section).contains { $0.selection.provider == section }
    }

    /// Nothing in the section can be chatted with but what the chat has already.
    func isUnconnected(_ section: ModelProvider) -> Bool {
        section == home && !isConnected && models(of: section).allSatisfy { $0.selection.provider == current }
    }

    private var startingHighlight: Int? {
        let visibleRows = rows
        // What is there before the provider's own models came is not for Return to choose.
        return visibleRows.firstIndex(where: \.isCurrent)
            ?? (visibleRows.isEmpty || waiting.contains(provider) ? nil : 0)
    }

    /// Returns a copy marking `providers` as awaiting catalogue results.
    func waiting(on providers: [ModelProvider]) -> ComposerModelBrowser {
        var copy         = self
        copy.waiting     = providers
        copy.highlighted = copy.startingHighlight
        return copy
    }

    /// Returns the displayed models for `section`: the provider's own, which are none while its catalogue is loading,
    /// and then those CLIProxyAPI carries.
    func models(of section: ModelProvider) -> [ComposerModelChoice.Item] {
        let carried = proxied[section] ?? []
        guard section != .cliProxy, !waiting.contains(section) else { return carried }

        let own = section == current
            ? menu.models
            : menu.others.first { $0.provider == section }?.models ?? []
        return own + carried
    }

    /// Selects a section in the rail, clears any active search, and resets the row highlight.
    mutating func show(_ next: ModelProvider) {
        guard rail.contains(next) else { return }

        provider    = next
        query       = ""
        highlighted = startingHighlight
        if region == .efforts { region = .list }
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
        let resting = browsed?.selection.effort ?? effort
        return efforts.contains(resting) ? resting : efforts.first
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
        // On the model it was on, wherever that is now.
        let visible = rows
        let held    = highlighted.flatMap { visible.indices.contains($0) ? visible[$0].selection : nil }
        let listed  = copy.rows
        copy.highlighted = listed.isEmpty
            ? nil
            : listed.firstIndex { $0.selection.provider == held?.provider && $0.selection.model == held?.model }
                ?? (highlighted ?? copy.startingHighlight).map { min($0, listed.count - 1) }
        // The efforts there are go by the highlight.
        copy.region            = copy.regions.contains(region) ? region : .list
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
