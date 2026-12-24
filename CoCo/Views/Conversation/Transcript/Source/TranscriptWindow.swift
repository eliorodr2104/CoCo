import Foundation

/// Bounded sliding window of messages and events for a single conversation.
nonisolated struct TranscriptWindow: Sendable, Equatable {

    static let pageSize = 50
    static let defaultEventLimit = 2000
    static let messageLimit = 3 * pageSize

    let conversationID: UUID
    let eventLimit: Int
    private(set) var messages: [MessageSnapshot] = []
    private(set) var events: [ConversationEvent] = []
    private(set) var elidedBefore: Set<UUID> = []
    private(set) var isAtOldest = true
    private(set) var isAtNewest = true
    private(set) var newestSequence = 0

    init(conversationID: UUID, eventLimit: Int = TranscriptWindow.defaultEventLimit) {
        self.conversationID = conversationID
        self.eventLimit = max(1, eventLimit)
    }

    static func opening(
        _ conversationID: UUID,
        around anchor: UUID?,
        from source: any ConversationWindowSource,
        eventLimit: Int = TranscriptWindow.defaultEventLimit
    ) async throws -> TranscriptWindow {
        var window = TranscriptWindow(conversationID: conversationID, eventLimit: eventLimit)
        let half = pageSize / 2

        if let anchor, let found = try await source.message(anchor), found.conversationID == conversationID {
            let page = try await source.messages(
                in: conversationID,
                around: found.sequence,
                before: half,
                after: half + 1
            )
            let hasMore = page.filter { $0.sequence >= found.sequence }.count > half
            window.messages = hasMore ? Array(page.dropLast()) : page
            window.isAtNewest = !hasMore
            window.isAtOldest = (window.messages.first?.sequence ?? 1) <= 1
            if hasMore {
                window.events = try await window.readEvents(
                    from: source,
                    start: window.lowerEventBound,
                    end: page[page.count - 1].createdAt
                )
            }
        } else {
            window.messages = try await source.messages(
                in: conversationID,
                around: Int.max,
                before: pageSize,
                after: 0
            )
            window.isAtNewest = true
            window.isAtOldest = (window.messages.first?.sequence ?? 1) <= 1
        }
        if window.isAtNewest {
            window.events = try await window.readEvents(
                from: source,
                start: window.lowerEventBound,
                end: .distantFuture
            )
            window.newestSequence = window.messages.last?.sequence ?? 0
        } else {
            window.newestSequence = try await window.readNewestSequence(from: source)
        }
        return window
    }

    func loadingOlder(from source: any ConversationWindowSource) async throws -> TranscriptWindow {
        guard !isAtOldest, let first = messages.first else { return self }
        let page = try await source.messages(
            in: conversationID,
            around: first.sequence,
            before: Self.pageSize,
            after: 0
        )
        var window = self
        window.messages = page + messages
        window.isAtOldest = (page.first?.sequence ?? 1) <= 1
        let earlier = try await window.readEvents(
            from: source,
            start: window.lowerEventBound,
            end: first.createdAt
        )
        // Without the start of a turn that `dropOldest` kept: it is among the earlier ones.
        window.events = earlier + events.filter { $0.timestamp >= first.createdAt }
        window.dropNewest(keeping: Self.messageLimit)
        return window
    }

    func loadingNewer(from source: any ConversationWindowSource) async throws -> TranscriptWindow {
        guard !isAtNewest, let last = messages.last else { return self }
        let page = try await source.messages(
            in: conversationID,
            around: last.sequence + 1,
            before: 0,
            after: Self.pageSize + 1
        )
        let hasMore = page.count > Self.pageSize
        guard let start = page.first?.createdAt else { return self }
        var window = self
        window.messages = messages + (hasMore ? Array(page.dropLast()) : page)
        window.isAtNewest = !hasMore
        let end = hasMore ? page[page.count - 1].createdAt : .distantFuture
        let later = try await window.readEvents(from: source, start: start, end: end)
        window.events = events + later
        if !hasMore { window.newestSequence = max(newestSequence, window.messages.last?.sequence ?? 0) }
        window.dropOldest(keeping: Self.messageLimit)
        return window
    }

    /// Reads again what may have changed at the end, and what arrived after it, within `messageLimit`. The oldest make
    /// room for the new ones unless `reading`, the message under the reader's eyes, is among them: then the window
    /// stays there and lets go of the end, as when earlier pages are loaded.
    func refreshingTail(
        from source: any ConversationWindowSource,
        reading    : UUID? = nil
    ) async throws -> TranscriptWindow {
        guard isAtNewest else {
            var window = self
            window.newestSequence = max(newestSequence, try await readNewestSequence(from: source))
            return window
        }
        let streaming = messages.first { !$0.isFromPerson && $0.delivery == .responding }
        let moving = [streaming, messages.last(where: \.isFromPerson)].compactMap { $0 }
        guard let tail = moving.min(by: { $0.sequence < $1.sequence }) ?? messages.last else {
            return try await Self.opening(conversationID, around: nil, from: source, eventLimit: eventLimit)
        }
        let page = try await source.messages(
            in: conversationID,
            around: tail.sequence,
            before: 0,
            after: eventLimit
        )
        var window = self
        window.messages = messages.filter { $0.sequence < tail.sequence } + page
        window.elidedBefore = elidedBefore.filter { id in
            events.contains { $0.id == id && $0.timestamp < tail.createdAt }
        }
        let fresh = try await window.readEvents(from: source, start: tail.createdAt, end: .distantFuture)
        window.events = events.filter { $0.timestamp < tail.createdAt } + fresh
        window.newestSequence = max(newestSequence, window.messages.last?.sequence ?? 0)
        if let reading, window.messages.dropLast(Self.messageLimit).contains(where: { $0.id == reading }) {
            window.dropNewest(keeping: Self.messageLimit)
        } else {
            window.dropOldest(keeping: Self.messageLimit)
        }
        return window
    }

    mutating func replacingInteraction(_ interaction: AgentInteraction) {
        guard let index = events.firstIndex(where: { $0.interaction?.id == interaction.id }) else {
            return
        }
        let existing = events[index]
        events[index] = ConversationEvent(
            id: existing.id,
            conversationID: existing.conversationID,
            authorID: existing.authorID,
            timestamp: existing.timestamp,
            localOrder: existing.localOrder,
            type: .interaction,
            summary: interaction.compactSummary,
            detail: interaction.detailText,
            interaction: interaction
        )
    }

    private mutating func dropNewest(keeping limit: Int) {
        guard messages.count > limit else { return }
        let bound = messages[limit].createdAt
        messages = Array(messages.prefix(limit))
        events = events.filter { $0.timestamp < bound }
        isAtNewest = false
        keepElisions()
    }

    private mutating func dropOldest(keeping limit: Int) {
        guard messages.count > limit else { return }
        messages = Array(messages.suffix(limit))
        let bound = messages[0].createdAt
        // A turn that goes on past the limit is still known to run, and since when.
        let start = events.last { $0.timestamp < bound && $0.type.isTurnEdge }
        events = events.filter { $0.timestamp >= bound || ($0.id == start?.id && $0.type == .executionStarted) }
        isAtOldest = false
        keepElisions()
    }

    private mutating func keepElisions() {
        let kept = Set(events.map(\.id))
        elidedBefore = elidedBefore.filter(kept.contains)
    }

    private func readNewestSequence(from source: any ConversationWindowSource) async throws -> Int {
        try await source.messages(in: conversationID, around: Int.max, before: 1, after: 0).last?.sequence ?? 0
    }

    private mutating func readEvents(
        from source: any ConversationWindowSource,
        start: Date,
        end: Date
    ) async throws -> [ConversationEvent] {
        let read = try await source.events(
            inConversation: conversationID,
            from: start,
            before: end,
            limit: eventLimit + 1
        )
        guard read.count > eventLimit else { return read }
        let kept = Array(read.suffix(eventLimit))
        elidedBefore.insert(kept[0].id)
        return kept
    }

    private var lowerEventBound: Date {
        isAtOldest || messages.isEmpty ? .distantPast : messages[0].createdAt
    }
}
