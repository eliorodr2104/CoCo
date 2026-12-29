import Foundation

/// Versioned, JSON-serializable snapshot of CoCo's sidebar hierarchy, conversation timeline,
/// per-thread drafts, and provider-scoped remote session bindings (`COCO-011`, `COCO-012`).
///
/// It has no field for credentials, raw ACP transport frames or attachment bytes. What people and agents write, and
/// what commands print, is kept as it is: a token that shows up in there is saved in the clear, so the file is one
/// only this account can open.
nonisolated struct PersistedConversationSnapshot: Sendable, Codable, Equatable {

    static let currentSchemaVersion = 1
    static let empty                = PersistedConversationSnapshot()

    struct ProjectRecord: Sendable, Codable, Equatable, Identifiable {
        let id        : UUID
        var name      : String
        var folderPath: String?
        var isExpanded: Bool
        // Optional, for the files written before them: see `ThreadRecord`.
        var isPinned  : Bool?
        var isArchived: Bool?
        var archivedAt: Date?

        init(
            id        : UUID,
            name      : String,
            folderPath: String? = nil,
            isExpanded: Bool = true,
            isPinned  : Bool? = nil,
            isArchived: Bool? = nil,
            archivedAt: Date? = nil
        ) {
            self.id         = id
            self.name       = name
            self.folderPath = folderPath
            self.isExpanded = isExpanded
            self.isPinned   = isPinned
            self.isArchived = isArchived
            self.archivedAt = archivedAt
        }
    }

    struct ThreadRecord: Sendable, Codable, Equatable, Identifiable {
        let id       : UUID
        let projectID: UUID
        var title    : String
        var status   : SidebarThreadStatus
        var updatedAt: Date
        // Optional, as whatever is added here has to be: a required field would make every file written before it
        // look corrupt.
        var hasUnreadReply: Bool?
        var isPinned      : Bool?
        var isArchived    : Bool?
        var archivedAt    : Date?
        var provider      : ModelProvider?

        init(
            id            : UUID,
            projectID     : UUID,
            title         : String,
            status        : SidebarThreadStatus = .idle,
            updatedAt     : Date,
            hasUnreadReply: Bool? = nil,
            isPinned      : Bool? = nil,
            isArchived    : Bool? = nil,
            archivedAt    : Date? = nil,
            provider      : ModelProvider? = nil
        ) {
            self.id             = id
            self.projectID      = projectID
            self.title          = title
            self.status         = status
            self.updatedAt      = updatedAt
            self.hasUnreadReply = hasUnreadReply
            self.isPinned       = isPinned
            self.isArchived     = isArchived
            self.archivedAt     = archivedAt
            self.provider       = provider
        }
    }

    struct MessageRecord: Sendable, Codable, Equatable, Identifiable {
        let id            : UUID
        let conversationID: UUID
        let authorID      : UUID?
        let text          : String
        let createdAt     : Date
        let sequence      : Int
        var delivery      : MessageDelivery
        let quotes        : [MessageQuote]
        let attachments   : [MessageAttachment]
        let isSteered     : Bool

        init(
            id            : UUID,
            conversationID: UUID,
            authorID      : UUID? = nil,
            text          : String,
            createdAt     : Date,
            sequence      : Int,
            delivery      : MessageDelivery = .completed,
            quotes        : [MessageQuote] = [],
            attachments   : [MessageAttachment] = [],
            isSteered     : Bool = false
        ) {
            self.id             = id
            self.conversationID = conversationID
            self.authorID       = authorID
            self.text           = text
            self.createdAt      = createdAt
            self.sequence       = sequence
            self.delivery       = delivery
            self.quotes         = quotes
            self.attachments    = attachments
            self.isSteered      = isSteered
        }

        init(from decoder: any Decoder) throws {
            let container       = try decoder.container(keyedBy: CodingKeys.self)
            self.id             = try container.decode(UUID.self, forKey: .id)
            self.conversationID = try container.decode(UUID.self, forKey: .conversationID)
            self.authorID       = try container.decodeIfPresent(UUID.self, forKey: .authorID)
            self.text           = try container.decode(String.self, forKey: .text)
            self.createdAt      = try container.decode(Date.self, forKey: .createdAt)
            self.sequence       = try container.decode(Int.self, forKey: .sequence)
            self.delivery       = try container.decode(MessageDelivery.self, forKey: .delivery)
            self.quotes         = try MessageQuote.saved(in: decoder)
            self.attachments    = try container.decode([MessageAttachment].self, forKey: .attachments)
            self.isSteered      = try container.decode(Bool.self, forKey: .isSteered)
        }

        init(from snapshot: MessageSnapshot) {
            self.id             = snapshot.id
            self.conversationID = snapshot.conversationID
            self.authorID       = snapshot.authorID
            self.text           = snapshot.text
            self.createdAt      = snapshot.createdAt
            self.sequence       = snapshot.sequence
            self.delivery       = snapshot.delivery
            self.quotes         = snapshot.quotes
            self.attachments    = snapshot.attachments
            self.isSteered      = snapshot.isSteered
        }

        var snapshot: MessageSnapshot {
            MessageSnapshot(
                id            : id,
                conversationID: conversationID,
                authorID      : authorID,
                text          : text,
                createdAt     : createdAt,
                sequence      : sequence,
                delivery      : delivery,
                quotes        : quotes,
                attachments   : attachments,
                isSteered     : isSteered
            )
        }
    }

    struct SuggestionRecord: Sendable, Codable, Equatable, Identifiable {
        let id     : String
        let label  : String
        let command: String
        let note   : String?

        init(
            id     : String,
            label  : String,
            command: String,
            note   : String? = nil
        ) {
            self.id      = id
            self.label   = label
            self.command = command
            self.note    = note
        }

        init(from suggestion: TerminalCommandSuggestion) {
            self.id      = suggestion.id
            self.label   = suggestion.label
            self.command = suggestion.command
            self.note    = suggestion.note
        }

        var suggestion: TerminalCommandSuggestion {
            TerminalCommandSuggestion(
                id     : id,
                label  : label,
                command: command,
                note   : note
            )
        }
    }

    struct EventRecord: Sendable, Codable, Equatable, Identifiable {
        let id            : UUID
        let conversationID: UUID
        let authorID      : UUID?
        let timestamp     : Date
        let localOrder    : Int
        let type          : ConversationEventType
        let summary       : String
        let detail        : String?
        let suggestions   : [SuggestionRecord]
        let handoff       : ProviderHandoff?

        init(
            id            : UUID,
            conversationID: UUID,
            authorID      : UUID? = nil,
            timestamp     : Date,
            localOrder    : Int,
            type          : ConversationEventType,
            summary       : String = "",
            detail        : String? = nil,
            suggestions   : [SuggestionRecord] = [],
            handoff       : ProviderHandoff? = nil
        ) {
            self.id             = id
            self.conversationID = conversationID
            self.authorID       = authorID
            self.timestamp      = timestamp
            self.localOrder     = localOrder
            self.type           = type
            self.summary        = summary
            self.detail         = detail
            self.suggestions    = suggestions
            self.handoff        = handoff
        }

        init(from event: ConversationEvent) {
            self.id             = event.id
            self.conversationID = event.conversationID
            self.authorID       = event.authorID
            self.timestamp      = event.timestamp
            self.localOrder     = event.localOrder
            self.type           = event.type
            self.summary        = event.summary
            self.detail         = event.detail
            self.suggestions    = event.suggestions.map(SuggestionRecord.init(from:))
            self.handoff        = event.handoff
        }

        var event: ConversationEvent {
            ConversationEvent(
                id            : id,
                conversationID: conversationID,
                authorID      : authorID,
                timestamp     : timestamp,
                localOrder    : localOrder,
                type          : type,
                summary       : summary,
                detail        : detail,
                interaction   : nil,
                suggestions   : suggestions.map(\.suggestion),
                handoff       : handoff
            )
        }
    }

    /// An event of a file that a later version may have written: a kind this one does not know is left out, instead of
    /// making the whole file unreadable.
    private struct KnownEvent: Decodable {

        private enum CodingKeys: String, CodingKey {

            case type
        }

        let record: EventRecord?

        init(from decoder: any Decoder) throws {
            let type = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .type)
            record = ConversationEventType(rawValue: type) == nil ? nil : try EventRecord(from: decoder)
        }
    }

    /// Provider-scoped remote session metadata for one local conversation thread.
    struct SessionBinding: Sendable, Codable, Equatable {
        let conversationID    : UUID
        let provider          : ModelProvider
        let sessionID         : String
        let profilePath       : String?
        let cwd               : String?
        let profileID         : UUID?
        let accountID         : String?
        let lastKnownMessageID: UUID?
        let modelSelection    : ModelSelection?

        init(
            conversationID    : UUID,
            provider          : ModelProvider,
            sessionID         : String,
            profilePath       : String? = nil,
            cwd               : String? = nil,
            profileID         : UUID? = nil,
            accountID         : String? = nil,
            lastKnownMessageID: UUID? = nil,
            modelSelection    : ModelSelection? = nil
        ) {
            self.conversationID     = conversationID
            self.provider           = provider
            self.sessionID          = sessionID
            self.profilePath        = profilePath
            self.cwd                = cwd
            self.profileID          = profileID
            self.accountID          = accountID
            self.lastKnownMessageID = lastKnownMessageID
            self.modelSelection     = modelSelection
        }
    }

    var schemaVersion   : Int
    var projects        : [ProjectRecord]
    var threads         : [ThreadRecord]
    var messages        : [MessageRecord]
    var events          : [EventRecord]
    var sessionBindings : [SessionBinding]
    var selectedThreadID: UUID?
    var draftProjectID  : UUID?
    /// The chat being written when it has no thread yet: nothing else tells whose draft that is.
    var newThreadID     : UUID?
    /// The project that chat is meant for, which is not `draftProjectID` while another chat is on screen.
    var newThreadProjectID: UUID?
    var drafts          : [String: ThreadDraft]

    init(
        schemaVersion   : Int = PersistedConversationSnapshot.currentSchemaVersion,
        projects        : [ProjectRecord] = [],
        threads         : [ThreadRecord] = [],
        messages        : [MessageRecord] = [],
        events          : [EventRecord] = [],
        sessionBindings : [SessionBinding] = [],
        selectedThreadID: UUID? = nil,
        draftProjectID  : UUID? = nil,
        newThreadID     : UUID? = nil,
        newThreadProjectID: UUID? = nil,
        drafts          : [UUID: ThreadDraft] = [:]
    ) {
        self.schemaVersion    = schemaVersion
        self.projects         = projects
        self.threads          = threads
        self.messages         = messages
        self.events           = events
        self.sessionBindings  = sessionBindings
        self.selectedThreadID = selectedThreadID
        self.draftProjectID   = draftProjectID
        self.newThreadID      = newThreadID
        self.newThreadProjectID = newThreadProjectID
        self.drafts           = Dictionary(
            uniqueKeysWithValues: drafts.map { ($0.key.uuidString, $0.value) }
        )
    }

    init(from decoder: any Decoder) throws {
        let container         = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion    = try container.decode(Int.self, forKey: .schemaVersion)
        self.projects         = try container.decodeIfPresent([ProjectRecord].self, forKey: .projects) ?? []
        self.threads          = try container.decodeIfPresent([ThreadRecord].self, forKey: .threads) ?? []
        self.messages         = try container.decodeIfPresent([MessageRecord].self, forKey: .messages) ?? []
        self.events           = try container.decodeIfPresent([KnownEvent].self, forKey: .events)?.compactMap(\.record) ?? []
        self.sessionBindings  = try container.decodeIfPresent([SessionBinding].self, forKey: .sessionBindings) ?? []
        self.selectedThreadID = try container.decodeIfPresent(UUID.self, forKey: .selectedThreadID)
        self.draftProjectID   = try container.decodeIfPresent(UUID.self, forKey: .draftProjectID)
        self.newThreadID      = try container.decodeIfPresent(UUID.self, forKey: .newThreadID)
        self.newThreadProjectID = try container.decodeIfPresent(UUID.self, forKey: .newThreadProjectID)
        self.drafts           = try container.decodeIfPresent([String: ThreadDraft].self, forKey: .drafts) ?? [:]
    }

    /// The new chat to go back to: only one with something written or attached is worth it.
    var unsentThreadID: UUID? {
        newThreadID.flatMap { drafts[$0.uuidString]?.hasContent == true ? $0 : nil }
    }

    var typedDrafts: [UUID: ThreadDraft] {
        var result: [UUID: ThreadDraft] = [:]
        for (key, value) in drafts {
            guard let id = UUID(uuidString: key) else { continue }
            result[id] = value
        }
        return result
    }

    var messagesByConversation: [UUID: [MessageSnapshot]] {
        var grouped: [UUID: [MessageSnapshot]] = [:]
        for record in messages {
            grouped[record.conversationID, default: []].append(record.snapshot)
        }
        for key in grouped.keys {
            grouped[key]?.sort { $0.sequence < $1.sequence }
        }
        return grouped
    }

    var eventsByConversation: [UUID: [ConversationEvent]] {
        var grouped: [UUID: [ConversationEvent]] = [:]
        for record in events {
            grouped[record.conversationID, default: []].append(record.event)
        }
        for key in grouped.keys {
            grouped[key]?.sort {
                if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
                return $0.localOrder < $1.localOrder
            }
        }
        return grouped
    }

    /// Rebuilds sidebar projects, thread ordering, and expanded project IDs from this snapshot.
    /// Does not fall back to `~` when a project's `folderPath` is missing or invalid.
    func restoreSidebarProjects() -> (projects: [SidebarProject], expandedProjectIDs: Set<UUID>) {
        // Files of earlier versions say when a chat was made, and its messages when it was last used.
        let lastMessages = messages.reduce(into: [UUID: Date]()) { dates, message in
            dates[message.conversationID] = max(dates[message.conversationID] ?? message.createdAt, message.createdAt)
        }
        var threadsByProject: [UUID: [SidebarThread]] = [:]
        for record in threads {
            threadsByProject[record.projectID, default: []].append(
                SidebarThread(
                    id            : record.id,
                    title         : record.title,
                    lastMessageAt : max(record.updatedAt, lastMessages[record.id] ?? record.updatedAt),
                    status        : record.status,
                    hasUnreadReply: record.hasUnreadReply ?? false,
                    isPinned      : record.isPinned ?? false,
                    isArchived    : record.isArchived ?? false,
                    archivedAt    : record.archivedAt,
                    provider      : record.provider ?? lastProvider(of: record.id)
                )
            )
        }

        var restoredProjects: [SidebarProject] = []
        var expandedIDs: Set<UUID> = []
        for project in projects {
            if project.isExpanded {
                expandedIDs.insert(project.id)
            }
            let folderURL = project.folderPath.flatMap { path -> URL? in
                let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return nil }
                return URL(fileURLWithPath: trimmed).standardizedFileURL
            }
            let projectThreads = (threadsByProject[project.id] ?? [])
                .sorted { $0.lastMessageAt > $1.lastMessageAt }
            restoredProjects.append(
                SidebarProject(
                    id        : project.id,
                    name      : project.name,
                    folderURL : folderURL,
                    threads   : projectThreads,
                    isPinned  : project.isPinned ?? false,
                    isArchived: project.isArchived ?? false,
                    archivedAt: project.archivedAt
                )
            )
        }
        return (restoredProjects, expandedIDs)
    }

    /// Who answered in a chat of a file that does not say: an agent it has a session with, and of several the one its
    /// composer was left on.
    private func lastProvider(of threadID: UUID) -> ModelProvider? {
        let known  = sessionBindings.filter { $0.conversationID == threadID }.map(\.provider)
        let chosen = drafts[threadID.uuidString]?.modelSelection?.provider
        return known.first { $0 == chosen } ?? known.last
    }

    /// Explicitly marks work that was still in flight during a previous app session as interrupted
    /// without automatically reissuing any prompts. An answer that came before and was not read stays unread.
    mutating func markInterruptedWork() {
        for index in threads.indices where [.working, .waiting].contains(threads[index].status) {
            threads[index].status = .error
        }
        for index in messages.indices {
            switch messages[index].delivery {
            case .pending, .sentToBackend, .responding:
                messages[index].delivery = .interrupted
            case .savedLocally, .completed, .interrupted:
                break
            }
        }
        closeOpenTurns()
    }

    /// Ends the turns that began and never ended, which would be shown as still thinking.
    private mutating func closeOpenTurns() {
        for (conversationID, timeline) in Dictionary(grouping: events, by: \.conversationID) {
            let turns = timeline.filter {
                [.executionStarted, .executionCompleted, .executionStopped, .executionFailed].contains($0.type)
            }
            guard let open = turns.max(by: { ($0.timestamp, $0.localOrder) < ($1.timestamp, $1.localOrder) }),
                  open.type == .executionStarted else { continue }

            let dates = timeline.map(\.timestamp)
                + messages.lazy.filter { $0.conversationID == conversationID }.map(\.createdAt)
            events.append(
                EventRecord(
                    id            : UUID(),
                    conversationID: conversationID,
                    authorID      : open.authorID,
                    // After everything the turn left, whatever breaks a tie.
                    timestamp     : (dates.max() ?? open.timestamp).addingTimeInterval(0.001),
                    localOrder    : (timeline.map(\.localOrder).max() ?? 0) + 1,
                    type          : .executionStopped,
                    summary       : "Interrupted"
                )
            )
        }
    }

    /// Flattens sidebar projects into normalized project and thread records.
    static func fromSidebarProjects(
        _ projects        : [SidebarProject],
        expandedProjectIDs: Set<UUID>
    ) -> (projects: [ProjectRecord], threads: [ThreadRecord]) {
        var projectRecords: [ProjectRecord] = []
        var threadRecords : [ThreadRecord]  = []

        for project in projects {
            projectRecords.append(
                ProjectRecord(
                    id        : project.id,
                    name      : project.name,
                    folderPath: project.folderURL?.standardizedFileURL.path,
                    isExpanded: expandedProjectIDs.contains(project.id),
                    isPinned  : project.isPinned ? true : nil,
                    isArchived: project.isArchived ? true : nil,
                    archivedAt: project.archivedAt
                )
            )
            for thread in project.threads {
                threadRecords.append(
                    ThreadRecord(
                        id            : thread.id,
                        projectID     : project.id,
                        title         : thread.title,
                        status        : thread.status,
                        updatedAt     : thread.lastMessageAt,
                        // Said only when true, so a file without news stays as it was.
                        hasUnreadReply: thread.hasUnreadReply ? true : nil,
                        isPinned      : thread.isPinned ? true : nil,
                        isArchived    : thread.isArchived ? true : nil,
                        archivedAt    : thread.archivedAt,
                        provider      : thread.provider
                    )
                )
            }
        }
        return (projectRecords, threadRecords)
    }

    /// Flattens in-memory message maps into ordered records preserving sequence and metadata.
    static func flattenMessages(
        _ map: [UUID: [MessageSnapshot]]
    ) -> [MessageRecord] {
        map.keys
            .sorted { $0.uuidString < $1.uuidString }
            .flatMap { key in
                (map[key] ?? [])
                    .sorted { $0.sequence < $1.sequence }
                    .map(MessageRecord.init(from:))
            }
    }

    /// Flattens in-memory event maps into ordered records preserving timestamp and `localOrder`.
    static func flattenEvents(
        _ map: [UUID: [ConversationEvent]]
    ) -> [EventRecord] {
        map.keys
            .sorted { $0.uuidString < $1.uuidString }
            .flatMap { key in
                (map[key] ?? [])
                    .sorted {
                        if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
                        return $0.localOrder < $1.localOrder
                    }
                    .map(EventRecord.init(from:))
            }
    }
}
