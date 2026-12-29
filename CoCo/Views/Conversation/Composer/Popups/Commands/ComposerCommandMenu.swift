#if os(macOS)
import Observation

/// Which commands of the agent the draft may mean, and the one the keys are on. The field keeps the keyboard.
@Observable
@MainActor
final class ComposerCommandMenu {

    private(set) var matches    : [AgentCommand] = []
    /// Always one of `matches` when there are any.
    private(set) var highlighted = 0

    /// Whether the pointer chose it, and not the keys.
    @ObservationIgnored
    private(set) var isPointed = false

    @ObservationIgnored
    private var commands: [AgentCommand] = []

    @ObservationIgnored
    private var query: String?

    /// Closed by the person, until another word is begun.
    @ObservationIgnored
    private var isDismissed = false

    var isOpen: Bool {
        !matches.isEmpty
    }

    func offer(_ commands: [AgentCommand]) {
        guard commands != self.commands else { return }

        self.commands = commands
        look()
    }

    /// Called at every key: a draft that is no command costs a look at its first character.
    func follow(_ draft: String) {
        let next = AgentCommand.query(in: draft)
        guard next != query else { return }

        query = next
        if next == nil { isDismissed = false }
        look()
    }

    func close() {
        isDismissed = query != nil
        look()
    }

    /// The pointer moved over the command at `index`.
    func point(at index: Int) {
        guard index != highlighted, matches.indices.contains(index) else { return }

        isPointed   = true
        highlighted = index
    }

    /// Whether the menu took `key`. A name that is whole already is left to the field, which sends it.
    func press(
        _ key : ComposerTextView.PopupKey,
        choose: (AgentCommand) -> Void
    ) -> Bool {
        guard isOpen else { return false }

        switch key {
            case .up:
                isPointed   = false
                highlighted = (highlighted + matches.count - 1) % matches.count
            case .down:
                isPointed   = false
                highlighted = (highlighted + 1) % matches.count
            case .run where matches[highlighted].key == query:
                return false
            case .run, .complete:
                choose(matches[highlighted])
            case .close:
                close()
        }
        return true
    }

    private func look() {
        let found = isDismissed ? [] : query.map { AgentCommand.matching($0, in: commands) } ?? []
        guard found != matches else { return }

        matches     = found
        isPointed   = false
        highlighted = 0
    }
}
#endif
