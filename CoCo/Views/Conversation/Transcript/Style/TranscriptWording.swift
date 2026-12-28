import Foundation

/// Centralized wording for transcript separators, tool lines, status cards and indicators.
nonisolated enum TranscriptWording {

    static let activityNotShown = "Earlier activity is not shown in this window."
    static let person = "You"

    /// What the agent is at while no tool runs: thinking, until it has said something.
    static func working(_ item: TranscriptItem) -> String {
        if case .thinking(_, let replies) = item.id, replies > 0 { "Working…" } else { "Thinking…" }
    }

    static func day(
        _ date: Date,
        calendar: Calendar = .current,
        now: Date = Date()
    ) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate("EEEE, d MMM")
        return formatter.string(from: date)
    }

    static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }

    /// Under the agent's message: `12:48 · Finished · 4s`, or what of it there is.
    static func footer(at date: Date?, turn: TurnStatus?) -> String? {
        let parts = [date.map(time), turn?.label].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func context(_ change: TranscriptItem.ContextChange, at date: Date) -> String {
        switch change {
        case .compacted: "Context compacted"
        case .compactedAutomatically: "Context compacted automatically"
        case .freshStart: "Started a fresh context"
        }
    }

    /// Who goes on with the chat, and what it was told.
    static func handoff(_ handoff: ProviderHandoff) -> String {
        let provider = handoff.to.title
        let name     = handoff.model.map { $0.hasPrefix(provider) ? $0 : "\(provider) · \($0)" } ?? provider
        return "\(name) continues from \(handoff.from.title), with this chat’s history"
    }

    static func plan(_ steps: [PlanStep]) -> String {
        "\(steps.count { $0.state == .completed }) of \(steps.count) done"
    }

    static func planStep(_ step: PlanStep, isOpen: Bool = false) -> String {
        "\(step.text), \(planState(step.state).lowercased())" + (isOpen ? step.detail.map { ": \($0)" } ?? "" : "")
    }

    static func planState(_ state: PlanStep.State) -> String {
        switch state {
        case .pending:    "Not started"
        case .inProgress: "In progress"
        case .completed:  "Done"
        }
    }

    static func failed(by name: String) -> String {
        name.isEmpty ? "The response failed." : "\(name) could not finish this response."
    }

    static func delivery(_ delivery: MessageDelivery, badge: DeliveryBadge?) -> String? {
        if let badge {
            switch badge {
            case .notSent: return "Not sent"
            case .steered: return "Steered"
            }
        }
        switch delivery {
        case .savedLocally: return "Saved"
        case .pending: return "Queued"
        case .sentToBackend: return "Sent"
        case .responding: return "Responding"
        case .completed: return nil
        case .interrupted: return "Stopped"
        }
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        if total < 1 { return "<1s" }
        if total < 60 { return "\(total)s" }
        let minutes = total / 60
        let remainder = total % 60
        if minutes < 60 {
            return remainder == 0 ? "\(minutes)m" : "\(minutes)m \(String(format: "%02d", remainder))s"
        }
        let hours = minutes / 60
        let remMinutes = minutes % 60
        return "\(hours)h \(remMinutes)m"
    }

    /// What a tool line did, in a few words. Its duration and state have places of their own in the row.
    static func toolSummary(
        _ steps: [ToolStep],
        ending : TranscriptItem.TurnEnding?
    ) -> String {
        guard ending != nil else {
            return steps.last?.line ?? "Working…"
        }
        guard steps.count != 1 else { return steps[0].line }

        let done     = steps.filter { $0.state != .failed }
        let files    = Set(done.filter { $0.kind == .edit }.map(\.target)).count
        let commands = steps.count { $0.kind == .command }
        let reads    = Set(done.filter { $0.kind == .read }.map(\.target)).count
        let failures = steps.count - done.count

        var clauses: [String] = []
        if files > 0 {
            clauses.append(files == 1 ? "changed 1 file" : "changed \(files) files")
        }
        if commands > 0 {
            clauses.append(commands == 1 ? "ran 1 command" : "ran \(commands) commands")
        }
        if clauses.isEmpty, reads > 0 {
            clauses.append(reads == 1 ? "read 1 file" : "read \(reads) files")
        }
        let tools = done.count { $0.kind == .tool || $0.kind == .web }
        if clauses.isEmpty, tools > 0 {
            clauses.append(tools == 1 ? "used 1 tool" : "used \(tools) tools")
        }
        if clauses.isEmpty {
            clauses.append(steps.isEmpty ? "completed" : "\(steps.count) steps")
        }

        let base  = clauses.joined(separator: " and ")
        var parts = [base.prefix(1).uppercased() + base.dropFirst()]
        if failures > 0 {
            parts.append("\(failures) failed")
        }
        if ending == .stopped {
            parts.append("stopped")
        }
        return parts.joined(separator: " · ")
    }

    static func newActivity(_ activity: TranscriptController.NewActivity, count: Int) -> String {
        switch activity {
        case .messages:
            count <= 1 ? "New message" : "\(count) new messages"
        case .sent:
            "Message sent"
        case .statusChanges:
            "Updated"
        }
    }

    static func header(
        for item: TranscriptItem,
        assistantName: String
    ) -> (name: String?, time: String) {
        let timeString = time(item.date)
        switch item.kind {
        case .assistantReply, .thinking:
            return (assistantName.isEmpty ? "Assistant" : assistantName, timeString)
        case .personMessage:
            return (nil, timeString)
        default:
            return (nil, timeString)
        }
    }

    static func accessibilityLabel(
        for item: TranscriptItem,
        assistantName: String,
        content: String?,
        showsTime: Bool = false
    ) -> String {
        switch item.kind {
        case .personMessage(_, let delivery, let badge):
            var parts = [person]
            if let status = self.delivery(delivery, badge: badge) { parts.append(status) }
            for quote in item.quotes {
                parts.append(quote.anchor.map { "commenting on \($0.name), \($0.words)" } ?? "quoting \(quote.excerpt)")
                if let note = quote.note { parts.append(note) }
            }
            if let content, !content.isEmpty { parts.append(content) }
            return parts.joined(separator: ", ")
        case .assistantReply(_, let isInterrupted):
            let name = assistantName.isEmpty ? "Assistant" : assistantName
            var parts = [name]
            if isInterrupted { parts.append("interrupted") }
            if let content, !content.isEmpty { parts.append(content) }
            if let footer = footer(at: showsTime ? item.date : nil, turn: item.turn) { parts.append(footer) }
            return parts.joined(separator: ", ")
        case .toolRun(let steps, let isExpanded, let ending, let duration):
            let summary = [toolSummary(steps, ending: ending), duration.map(self.duration)]
                .compactMap(\.self)
                .joined(separator: ", ")
            return isExpanded ? "\(summary), expanded" : "\(summary), collapsed"
        case .agentInteraction(let interaction):
            if interaction.isCollapsed {
                return "\(interaction.compactSummary), collapsed"
            }
            return interaction.compactSummary
        case .thinking:
            return working(item)
        case .daySeparator(let label):
            return label
        case .contextSeparator(let change):
            return context(change, at: item.date)
        case .providerChanged(let handoff):
            return self.handoff(handoff)
        case .plan(let steps, let open, _):
            let words = steps.enumerated().map { planStep($1, isOpen: open.contains($0)) }
            return "Plan, \(plan(steps)): \(words.joined(separator: "; "))"
        case .notice(let text):
            return NoticeLine(text).spoken
        case .executionFailed(let reason, _):
            return reason.isEmpty ? failed(by: assistantName) : "\(failed(by: assistantName)) \(reason)"
        case .turnEnded(let status):
            return status.label
        case .activityNotShown:
            return activityNotShown
        }
    }

    static func codeBlock(language: String?) -> String {
        guard let language = language?.trimmingCharacters(in: .whitespacesAndNewlines), !language.isEmpty else {
            return "Code block"
        }
        return "\(language) code block"
    }

    static func action(
        _ action: RowAction,
        in text : PreparedText,
        quotes  : [MessageQuote] = []
    ) -> String {
        switch action {
        case .copyBlock(let index):
            text.blocks.indices.contains(index) && !text.blocks[index].isCompleteCode ? "Copy output" : "Copy code"
        case .openLink(let destination, _, _):
            if let file = FileReference(destination) {
                "Open \(file.name)" + (file.line.map { ", line \($0)" } ?? "")
            } else {
                "Open link \(destination)"
            }
        case .openQuote(let index):
            if quotes.indices.contains(index), let anchor = quotes[index].anchor {
                "Show \(anchor.name), \(anchor.words)"
            } else {
                "Go to quoted message" + (index > 0 ? " \(index + 1)" : "")
            }
        case .openAttachment(let block, let tile):
            AttachmentShelf.actionName(tile, of: block, in: text)
        case .copyError:
            "Copy error"
        case .askToFix:
            "Ask to fix"
        case .addPiece(let index):
            text.blocks.indices.contains(index) && text.blocks[index].isCompleteCode ? "Add code to your message" : "Add to your message"
        case .togglePlanStep(let index):
            (text.blocks.contains { $0.kind == .planStep(index: index, isOpen: true) } ? "Hide" : "Show") + " details of step \(index + 1)"
        case .copyMessage:
            "Copy message"
        case .reply:
            "Reply"
        case .replay:
            "Ask again"
        case .fork:
            "Fork from here"
        }
    }
}
