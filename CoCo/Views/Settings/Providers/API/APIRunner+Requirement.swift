#if os(macOS)
nonisolated extension APIRunner {

    /// What the server has to offer for it.
    var requirement: String {
        switch self {
        case .claude: "The server needs the Messages API."
        case .codex:  "The server needs the Responses API."
        }
    }
}
#endif
