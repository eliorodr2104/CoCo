#if os(macOS)
/// Where the list of agents is between empty and read. Once something is shown it stays until newer facts replace it.
nonisolated struct ProviderListState: Sendable, Equatable {

    enum Phase: Sendable, Equatable {
        /// Nothing is known yet: only then is there a place kept for it.
        case loading
        case ready
        /// What is known is shown while it is read again.
        case refreshing
    }

    private(set) var agents: [ModelProvider: ProviderAgent] = [:]

    private var begun   = 0
    private var finished = 0

    var phase: Phase {
        if finished == 0 { return .loading }

        return finished < begun ? .refreshing : .ready
    }

    /// Gives the number to finish with.
    mutating func begin() -> Int {
        begun += 1
        return begun
    }

    /// A reading that was overtaken by a later one is dropped.
    mutating func finish(
        _ number   : Int,
        with agents: [ModelProvider: ProviderAgent]
    ) {
        guard number > finished else { return }

        finished    = number
        self.agents = agents
    }
}
#endif
