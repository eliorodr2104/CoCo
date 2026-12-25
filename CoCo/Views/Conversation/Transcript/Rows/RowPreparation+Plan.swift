#if os(macOS)
import AppKit

nonisolated extension RowPreparation {

    /// A line for each step, told apart by its mark and by its weight, and not by colour alone.
    static func plan(_ steps: [PlanStep]) -> PreparedText {
        var title = PreparedBlock(kind: .text)
        title.append("Plan", role: .toolTitle)
        title.append("   \(TranscriptWording.plan(steps))", role: .toolPlace)

        var list = PreparedBlock(kind: .text)
        for (index, step) in steps.enumerated() {
            let (mark, markRole, role): (String, PreparedText.Role, PreparedText.Role) = switch step.state {
            case .completed:  ("✓", .gitAdded, .toolCaption)
            case .inProgress: ("▸", .toolTarget, .toolTitle)
            case .pending:    ("○", .toolPlace, .toolCaption)
            }
            if index > 0 { list.append("\n", role: role, indent: 1, hangs: true) }
            list.append("\(mark)\t", role: markRole, indent: 1, hangs: true)
            list.append(step.text, role: role, indent: 1, hangs: true)
        }
        return PreparedText(blocks: [title, list])
    }
}
#endif
