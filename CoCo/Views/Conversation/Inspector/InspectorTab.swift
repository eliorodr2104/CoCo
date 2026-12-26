#if os(macOS)
import Foundation

/// One of the tabs of `Details`: a part of the project, or a terminal docked beside them.
nonisolated enum InspectorTab: Sendable, Hashable {

    case section(GitSection)
    /// By its session's id.
    case terminal(UUID)

    /// In the order they are shown: the open parts of the project first, whatever is docked.
    static func all(
        sections : [GitSection],
        terminals: [UUID]
    ) -> [InspectorTab] {
        sections.map(InspectorTab.section) + terminals.map(InspectorTab.terminal)
    }

    /// The terminal that was asked for if it is docked, or else the part of the project, or else any terminal there is.
    /// Nil only when nothing is open.
    static func chosen(
        section        : GitSection?,
        terminal       : UUID?,
        among terminals: [UUID]
    ) -> InspectorTab? {
        if let terminal, terminals.contains(terminal) { return .terminal(terminal) }

        return section.map(InspectorTab.section) ?? terminals.first.map(InspectorTab.terminal)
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
