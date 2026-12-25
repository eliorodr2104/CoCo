import Foundation

/// Projects a `TranscriptWindow` of messages and events into ordered `TranscriptItem` rows.
nonisolated enum ConversationProjection {

    static let groupInterval: TimeInterval = 5 * 60

    static func project(
        _ window: TranscriptWindow,
        expanded: Set<TranscriptItem.ID> = [],
        opensToolSteps: Bool = false,
        calendar: Calendar = .current,
        now: Date = Date()
    ) -> [TranscriptItem] {
        var items: [TranscriptItem] = []

        enum TimelineEntry {
            case message(MessageSnapshot)
            case event(ConversationEvent)

            var date: Date {
                switch self {
                case .message(let m): m.createdAt
                case .event(let e): e.timestamp
                }
            }

            var tieBreaker: Int {
                switch self {
                // It is dated as the message it stands over.
                case .event(let e) where e.type == .providerChanged: 0
                case .event(let e): e.localOrder
                case .message(let m): m.sequence
                }
            }
        }

        var entries: [TimelineEntry] = []
        entries.reserveCapacity(window.messages.count + window.events.count)
        for message in window.messages { entries.append(.message(message)) }
        for event in window.events { entries.append(.event(event)) }
        entries.sort { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            return lhs.tieBreaker < rhs.tieBreaker
        }

        var lastDay: Date?
        var activeExecutionID: UUID?
        var executionStartDate: Date?
        var repliesInExecution = 0
        var lastAuthor: UUID?
        var lastMessageDate: Date?
        var lastMessageWasPerson = false
        var currentSteps: [ToolStep] = []
        var currentToolID: TranscriptItem.ID?
        var currentToolDate: Date?
        var currentToolAuthor: UUID?
        /// The last plan, and the turn it is of.
        var lastPlan: (index: Int, execution: UUID?)?

        func flushToolRun(ending: TranscriptItem.TurnEnding?) {
            guard let id = currentToolID, let date = currentToolDate, !currentSteps.isEmpty else {
                currentSteps = []
                currentToolID = nil
                currentToolDate = nil
                currentToolAuthor = nil
                return
            }
            // Its own time: the turn's is said once, at its end.
            let duration = ending == nil ? nil : ToolStep.span(of: currentSteps)
            let isExpanded = expanded.contains(id) != opensToolSteps
            items.append(
                TranscriptItem(
                    id: id,
                    kind: .toolRun(
                        steps: currentSteps,
                        isExpanded: isExpanded,
                        ending: ending,
                        duration: duration
                    ),
                    date: date,
                    authorID: currentToolAuthor,
                    continuesGroup: false
                )
            )
            currentSteps = []
            currentToolID = nil
            currentToolDate = nil
            currentToolAuthor = nil
        }

        /// How the turn under way ended, said by its last reply. Returns it when there is none to say it.
        func endTurn(_ ending: TranscriptItem.TurnEnding, at date: Date) -> TurnStatus? {
            let elapsed = executionStartDate.map { date.timeIntervalSince($0) }
            let status  = TurnStatus(ending: ending, duration: elapsed.flatMap { $0 > 0 ? $0 : nil })
            let isKnown = activeExecutionID != nil
            activeExecutionID = nil
            executionStartDate = nil
            repliesInExecution = 0
            guard isKnown, let last = items.indices.last, case .assistantReply = items[last].kind else { return status }

            items[last].turn = status
            return nil
        }

        func ensureDaySeparator(for date: Date) {
            let day = calendar.startOfDay(for: date)
            guard day != lastDay else { return }
            lastDay = day
            items.append(
                TranscriptItem(
                    id: .day(day),
                    kind: .daySeparator(label: TranscriptWording.day(day, calendar: calendar, now: now)),
                    date: day,
                    authorID: nil,
                    continuesGroup: false
                )
            )
            lastMessageDate = nil
        }

        for entry in entries {
            switch entry {
            case .event(let event):
                if window.elidedBefore.contains(event.id) {
                    items.append(
                        TranscriptItem(
                            id: .notice(event.id),
                            kind: .activityNotShown,
                            date: event.timestamp,
                            authorID: nil,
                            continuesGroup: false
                        )
                    )
                }
                switch event.type {
                case .executionStarted:
                    activeExecutionID = event.id
                    executionStartDate = event.timestamp
                    repliesInExecution = 0
                case .toolStarted, .toolCompleted, .toolFailed:
                    ensureDaySeparator(for: event.timestamp)
                    if currentToolID == nil {
                        currentToolID = .toolRun(event.id)
                        currentToolDate = event.timestamp
                        currentToolAuthor = event.authorID
                    }
                    ToolStep.record(event, in: &currentSteps)
                case .executionCompleted:
                    flushToolRun(ending: .completed)
                    if let status = endTurn(.completed, at: event.timestamp), !items.isEmpty {
                        items.append(
                            TranscriptItem(
                                id: .event(event.id),
                                kind: .turnEnded(status),
                                date: event.timestamp,
                                authorID: event.authorID,
                                continuesGroup: false
                            )
                        )
                        lastMessageDate = nil
                    }
                case .executionStopped:
                    flushToolRun(ending: .stopped)
                    if let status = endTurn(.stopped, at: event.timestamp) {
                        ensureDaySeparator(for: event.timestamp)
                        items.append(
                            TranscriptItem(
                                id: .event(event.id),
                                kind: .turnEnded(status),
                                date: event.timestamp,
                                authorID: event.authorID,
                                continuesGroup: false
                            )
                        )
                    }
                    lastMessageDate = nil
                case .executionFailed:
                    flushToolRun(ending: .failed)
                    ensureDaySeparator(for: event.timestamp)
                    items.append(
                        TranscriptItem(
                            id: .event(event.id),
                            kind: .executionFailed(
                                reason: event.detail ?? event.summary,
                                suggestions: event.suggestions
                            ),
                            date: event.timestamp,
                            authorID: event.authorID,
                            continuesGroup: false,
                            turn: executionStartDate == nil ? nil : endTurn(.failed, at: event.timestamp)
                        )
                    )
                    activeExecutionID = nil
                    repliesInExecution = 0
                    lastMessageDate = nil
                case .contextCompacted:
                    flushToolRun(ending: .completed)
                    ensureDaySeparator(for: event.timestamp)
                    items.append(
                        TranscriptItem(
                            id: .event(event.id),
                            kind: .contextSeparator(.compacted),
                            date: event.timestamp,
                            authorID: nil,
                            continuesGroup: false
                        )
                    )
                    lastMessageDate = nil
                case .contextCompactedAutomatically:
                    flushToolRun(ending: .completed)
                    ensureDaySeparator(for: event.timestamp)
                    items.append(
                        TranscriptItem(
                            id: .event(event.id),
                            kind: .contextSeparator(.compactedAutomatically),
                            date: event.timestamp,
                            authorID: nil,
                            continuesGroup: false
                        )
                    )
                    lastMessageDate = nil
                case .contextFreshStart:
                    flushToolRun(ending: .completed)
                    ensureDaySeparator(for: event.timestamp)
                    items.append(
                        TranscriptItem(
                            id: .event(event.id),
                            kind: .contextSeparator(.freshStart),
                            date: event.timestamp,
                            authorID: nil,
                            continuesGroup: false
                        )
                    )
                    lastMessageDate = nil
                case .providerChanged:
                    guard let handoff = event.handoff else { continue }
                    flushToolRun(ending: .completed)
                    ensureDaySeparator(for: event.timestamp)
                    items.append(
                        TranscriptItem(
                            id: .event(event.id),
                            kind: .providerChanged(handoff),
                            date: event.timestamp,
                            authorID: nil,
                            continuesGroup: false
                        )
                    )
                    lastMessageDate = nil
                case .planUpdated, .notice:
                    // It goes over the tool line under way, which it does not interrupt.
                    let steps = event.type == .planUpdated ? PlanStep.read(event.summary) : []
                    guard event.type == .notice || !steps.isEmpty else { continue }
                    ensureDaySeparator(for: event.timestamp)
                    let open = Set(steps.indices.filter { expanded.contains(.planStep(event: event.id, index: $0)) })
                    if event.type == .planUpdated { lastPlan = (items.count, activeExecutionID) }
                    items.append(
                        TranscriptItem(
                            id: .event(event.id),
                            kind: event.type == .notice ? .notice(event.summary) : .plan(steps, open: open),
                            date: event.timestamp,
                            authorID: event.authorID,
                            continuesGroup: false
                        )
                    )
                    lastMessageDate = nil
                case .interaction:
                    guard let interaction = event.interaction else { continue }
                    flushToolRun(ending: nil)
                    ensureDaySeparator(for: event.timestamp)
                    items.append(
                        TranscriptItem(
                            id: .interaction(interaction.id),
                            kind: .agentInteraction(interaction),
                            date: event.timestamp,
                            authorID: event.authorID,
                            continuesGroup: false
                        )
                    )
                    lastMessageDate = nil
                }

            case .message(let message):
                ensureDaySeparator(for: message.createdAt)
                let sameSide = (message.isFromPerson == lastMessageWasPerson)
                    && (message.authorID == lastAuthor)
                let closeEnough = lastMessageDate.map { message.createdAt.timeIntervalSince($0) <= groupInterval } ?? false
                let continues = sameSide && closeEnough && currentToolID == nil

                if !message.isFromPerson {
                    flushToolRun(ending: activeExecutionID == nil ? .completed : nil)
                    if activeExecutionID != nil {
                        repliesInExecution += 1
                    }
                    items.append(
                        TranscriptItem(
                            id: .message(message.id),
                            kind: .assistantReply(
                                text: message.text,
                                isInterrupted: message.delivery == .interrupted
                            ),
                            date: message.createdAt,
                            authorID: message.authorID,
                            continuesGroup: continues,
                            quotes: message.quotes,
                            attachments: message.attachments
                        )
                    )
                } else {
                    flushToolRun(ending: nil)
                    let badge = message.isSteered ? .steered : DeliveryBadge(message.delivery)
                    items.append(
                        TranscriptItem(
                            id: .message(message.id),
                            kind: .personMessage(
                                text: MessageAttachment.shown(message.text, attaching: message.attachments),
                                delivery: message.delivery,
                                badge: badge
                            ),
                            date: message.createdAt,
                            authorID: nil,
                            continuesGroup: continues,
                            quotes: message.quotes,
                            attachments: message.attachments
                        )
                    )
                }
                lastMessageWasPerson = message.isFromPerson
                lastAuthor = message.authorID
                lastMessageDate = message.createdAt
            }
        }

        flushToolRun(ending: activeExecutionID == nil ? .completed : nil)

        if let lastPlan, activeExecutionID != nil, lastPlan.execution == activeExecutionID,
           case .plan(let steps, let open, _) = items[lastPlan.index].kind {
            items[lastPlan.index] = items[lastPlan.index].with(kind: .plan(steps, open: open, isLive: true))
        }

        // Only the last run of a turn still going can be running: the turn has moved on from the others, and
        // from that one too once it answers with every call back.
        var lastRun = activeExecutionID == nil ? nil : items.lastIndex {
            if case .toolRun = $0.kind { true } else { false }
        }
        if let run = lastRun, case .toolRun(let steps, _, _, _) = items[run].kind,
           !steps.contains(where: { $0.state == .running }),
           items[run...].contains(where: { if case .assistantReply = $0.kind { true } else { false } }) {
            lastRun = nil
        }
        for index in items.indices where index != lastRun && items[index].isRunningTools {
            guard case .toolRun(let steps, let isExpanded, _, _) = items[index].kind else { continue }
            items[index] = items[index].with(
                kind: .toolRun(steps: steps, isExpanded: isExpanded, ending: .completed, duration: ToolStep.span(of: steps))
            )
        }

        // One line at a time says the agent is at work: a tool line that runs does, and with a request pending
        // it is the person's turn.
        if let activeExecutionID, items.last?.isRunningTools != true, !RunningTurn.waitsForPerson(items) {
            items.append(
                TranscriptItem(
                    id: .thinking(execution: activeExecutionID, replies: repliesInExecution),
                    kind: .thinking,
                    date: now,
                    authorID: lastAuthor,
                    continuesGroup: false
                )
            )
        }

        // Mark the final bubble of each contiguous group. What the agent says on its way to an answer ends none.
        for index in items.indices {
            guard items.indices.contains(index + 1) else {
                items[index].endsGroup = true
                continue
            }
            let next = items[index + 1]
            let isOnItsWay = if case .assistantReply = items[index].kind, items[index].turn == nil {
                switch next.kind {
                case .assistantReply, .toolRun, .thinking, .agentInteraction: true
                default: false
                }
            } else {
                false
            }
            items[index].endsGroup = !next.continuesGroup && !isOnItsWay
        }

        return items
    }
}
