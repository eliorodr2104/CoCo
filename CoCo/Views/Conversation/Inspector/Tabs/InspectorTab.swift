#if os(macOS)
import Foundation

/// One of the tabs of `Details`: a part of the project, a terminal docked beside them, or what the middle of the window
/// has beside it.
nonisolated enum InspectorTab: Sendable, Hashable {

    /// The chat, while the project's files are in the middle.
    case chat
    /// A file that is looked at, while the chat is.
    case file
    case section(GitSection)
    /// By its session's id.
    case terminal(UUID)

    /// In the order they are shown: what is beside the middle, the open parts of the project, and whatever is docked.
    static func all(
        beside   : InspectorTab? = nil,
        sections : [GitSection],
        terminals: [UUID]
    ) -> [InspectorTab] {
        [beside].compactMap(\.self) + sections.map(InspectorTab.section) + terminals.map(InspectorTab.terminal)
    }

    /// What is beside the middle if that was asked for, or the terminal that was if it is docked, or else the part of the
    /// project, or else whatever there is. Nil only when nothing is open.
    static func chosen(
        beside         : InspectorTab? = nil,
        showsBeside    : Bool = false,
        section        : GitSection?,
        terminal       : UUID?,
        among terminals: [UUID]
    ) -> InspectorTab? {
        if showsBeside, let beside { return beside }
        if let terminal, terminals.contains(terminal) { return .terminal(terminal) }

        return section.map(InspectorTab.section) ?? beside ?? terminals.first.map(InspectorTab.terminal)
    }

    /// Whether a terminal was docked and is not any more. One that is still to be docked is waited for.
    static func isGone(
        _ terminal: UUID?,
        from old  : [UUID],
        to new    : [UUID]
    ) -> Bool {
        guard let terminal else { return false }

        return old.contains(terminal) && !new.contains(terminal)
    }

    /// Only a shell that runs has something to lose.
    static func asksBeforeClosing(_ state: TerminalSessionState) -> Bool {
        if case .running = state { true } else { false }
    }
}
#endif
