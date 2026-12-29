#if os(macOS)
/// One of the few things between a provider and its first chat.
nonisolated struct ProviderStep: Sendable, Equatable, Identifiable {

    enum State: Sendable, Hashable {
        case done
        /// The one to do now.
        case current
        /// To do now, and what keeps the rest waiting.
        case attention
        case failed
        case upcoming

        /// For who does not see the marker.
        var words: String {
            switch self {
            case .done:      "Done"
            case .current:   "Next"
            case .attention: "Needs you"
            case .failed:    "Failed"
            case .upcoming:  "Later"
            }
        }
    }

    let title: String
    let state: State

    var id: String { title }
}
#endif
