#if os(macOS)
import Foundation

/// One of the tabs of `Details`: a part of the project, or a terminal docked beside them.
nonisolated enum InspectorTab: Sendable, Hashable {

    case section(GitSection)
    /// By its session's id.
    case terminal(UUID)

    var isTerminal: Bool {
        if case .terminal = self { true } else { false }
    }

    /// In the order they are shown: the project's own parts first, whatever is docked.
    static func all(terminals: [UUID]) -> [InspectorTab] {
        GitSection.allCases.map(InspectorTab.section) + terminals.map(InspectorTab.terminal)
    }

    /// The terminal that was asked for if it is docked, or else the part of the project.
    static func chosen(
        section        : GitSection,
        terminal       : UUID?,
        among terminals: [UUID]
    ) -> InspectorTab {
        if let terminal, terminals.contains(terminal) { .terminal(terminal) } else { .section(section) }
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
