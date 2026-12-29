#if os(macOS)
import AppKit

nonisolated extension RowPreparation {

    /// The title, and a line for each step, whose state its node on the rail says (`PlanRailView`). An open step says
    /// all of its title, then what it is about and where it stands.
    static func plan(_ steps: [PlanStep], open: Set<Int>) -> PreparedText {
        var header = PreparedBlock(kind: .planHeader)
        header.append("Plan", role: .toolTitle)
        header.append("   \(TranscriptWording.plan(steps))", role: .toolPlace)

        var blocks = [header]
        for (index, step) in steps.enumerated() {
            var title = PreparedBlock(kind: .planStep(index: index, isOpen: open.contains(index)))
            title.append(step.text, role: step.state == .inProgress ? .toolTitle : .toolCaption)
            blocks.append(title)
            guard open.contains(index) else { continue }

            var detail = PreparedBlock(kind: .planDetail(index: index))
            if let words = step.detail { detail.append("\(words)\n", role: .toolThought) }
            detail.append("Step \(index + 1) of \(steps.count) · \(TranscriptWording.planState(step.state))", role: .toolPlace)
            blocks.append(detail)
        }
        return PreparedText(blocks: blocks)
    }
}
#endif
