#if os(macOS)
/// What an empty `Details` offers to open: any part of the project, or a new terminal.
nonisolated enum InspectorCard: Sendable, Hashable, Identifiable {

    case section(GitSection)
    case terminal

    var id: Self { self }

    var title: String {
        switch self {
        case .section(let section): section.title
        case .terminal:             "Terminal"
        }
    }

    var symbol: String {
        switch self {
        case .section(let section): InspectorAddMenu.symbol(of: section)
        case .terminal:             "terminal"
        }
    }

    var help: String {
        switch self {
        case .section(let section): section.help
        case .terminal:             "A new shell beside the chat"
        }
    }

    /// A shell starts in the project's folder, and the rest is read from the repository there.
    func isAvailable(hasFolder: Bool, isRepository: Bool) -> Bool {
        hasFolder && (isRepository || self == .terminal)
    }

    /// In the order of the toolbar's menu.
    static func all(offersTerminal: Bool) -> [InspectorCard] {
        GitSection.allCases.map(InspectorCard.section) + (offersTerminal ? [.terminal] : [])
    }
}
#endif
