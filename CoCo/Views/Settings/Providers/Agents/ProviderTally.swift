#if os(macOS)
/// How many agents there are of each sort. Those CoCo cannot chat with yet are of none.
nonisolated struct ProviderTally: Sendable, Equatable {

    /// They answered. The rest that was found is only ready.
    private(set) var connected = 0
    private(set) var ready     = 0
    private(set) var attention = 0
    private(set) var notFound  = 0

    init(_ badges: [ProviderBadge]) {
        for badge in badges {
            if badge.needsAttention {
                attention += 1
            } else if badge == .connected {
                connected += 1
            } else if badge == .notFound {
                notFound += 1
            } else if badge != .notSetUp {
                // One being tested was found, too.
                ready += 1
            }
        }
    }
}
#endif
