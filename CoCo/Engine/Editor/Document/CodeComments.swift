#if os(macOS)
import Foundation
import Observation

/// What the person said of the files' lines, in every chat, for as long as the app runs.
///
/// The chat tells it which comments are in a message that is not sent (`follow`), and which are with the agent and what
/// that says (`begin`, `hear`, `end`). The files that are open show those on their lines, and keep them on those.
@Observable
@MainActor
final class CodeComments {

    private(set) var all: [CodeComment] = []

    /// Sends some at once, or as soon as the agent is done.
    @ObservationIgnored
    var onSend: ([MessageQuote]) -> Void = { _ in }

    /// Puts one in the message that is being written, or a new version in the place of the one that is there.
    @ObservationIgnored
    var onBatch: (MessageQuote) -> Void = { _ in }

    /// Sends all that are in that message, and leaves the rest of it.
    @ObservationIgnored
    var onSendBatch: () -> Void = {}

    /// Takes one out of it.
    @ObservationIgnored
    var onRemove: (CodeComment.ID) -> Void = { _ in }

    /// Shows one in its chat.
    @ObservationIgnored
    var onShow: (CodeComment) -> Void = { _ in }

    /// Opens what an answer links to.
    @ObservationIgnored
    var onOpenLink: (String) -> Void = { _ in }

    /// The files that are open.
    @ObservationIgnored
    private let documents = NSHashTable<EditorDocument>.weakObjects()

    /// What is being said, by turn.
    @ObservationIgnored
    private var turns: [UUID: CommentReplies] = [:]

    var batched: [CodeComment] { all.filter { $0.stage == .batched } }

    subscript(id: CodeComment.ID) -> CodeComment? { all.first { $0.id == id } }

    // MARK: Files

    /// Has an open file show those on its lines.
    func attach(_ document: EditorDocument) {
        documents.add(document)
        if all.contains(where: document.holds) { document.showComments() }
    }

    private func show(_ changed: [CodeComment]) {
        guard !changed.isEmpty else { return }

        for document in documents.allObjects where changed.contains(where: document.holds) { document.showComments() }
    }

    /// Those of `quotes` that are on a file that is open, with its lines as they are by now.
    func refreshed(_ quotes: [MessageQuote]) async -> [MessageQuote] {
        let known = quotes.compactMap { self[$0.id] }
        guard !known.isEmpty else { return quotes }

        for document in documents.allObjects where known.contains(where: document.holds) { await document.placeComments() }
        return quotes.map { quote in known.first { $0.id == quote.id }?.quote.with(note: quote.note) ?? quote }
    }

    // MARK: Writing

    /// Adds one that is to be written.
    func add(_ comment: CodeComment) {
        all.append(comment)
        show([comment])
    }

    func remove(_ comment: CodeComment) {
        // It is out of the message first, or it would be back with the next look at that.
        if comment.isHeld { onRemove(comment.id) }
        drop { $0.id == comment.id }
    }

    /// Opens the field again on one that is not sent yet.
    func edit(_ comment: CodeComment) {
        comment.words     = comment.note ?? ""
        comment.isWriting = true
        comment.takeKeyboard()
    }

    /// Closes the field. What was not said yet is gone.
    func cancel(_ comment: CodeComment) {
        comment.isWriting = false
        comment.words     = ""
        if comment.stage == .new { drop { $0.id == comment.id } }
    }

    func send(_ comment: CodeComment) async {
        guard await takeWords(of: comment) else { return }

        comment.stage = .waiting
        onSend([comment.quote])
    }

    func batch(_ comment: CodeComment) async {
        guard await takeWords(of: comment) else { return }

        comment.stage = .batched
        onBatch(comment.quote)
    }

    /// Closes the field with what is in it, once it is known where the lines are. False when there is nothing in it.
    private func takeWords(of comment: CodeComment) async -> Bool {
        _ = await refreshed([comment.quote])
        // The key can have been pressed twice.
        guard comment.isWriting, !comment.isBlank else { return false }

        comment.note      = comment.words
        comment.words     = ""
        comment.isWriting = false
        return true
    }

    private func drop(_ isGone: (CodeComment) -> Bool) {
        let gone = all.filter(isGone)
        guard !gone.isEmpty else { return }

        all.removeAll(where: isGone)
        show(gone)
    }

    // MARK: The chat

    /// Those in the messages of the chat on screen that are not sent: what is written there, or taken out, is here as well.
    func follow(
        drafted  : [MessageQuote],
        waiting  : [MessageQuote],
        in folder: URL?
    ) {
        var held = Set<UUID>()
        var new : [CodeComment] = []
        for (quote, stage) in drafted.map({ ($0, CodeComment.Stage.batched) }) + waiting.map({ ($0, .waiting) }) where quote.anchor != nil {
            held.insert(quote.id)
            guard let comment = known(quote, in: folder, adding: &new) else { continue }

            if comment.stage != stage { comment.stage = stage }
            if comment.note != quote.note { comment.note = quote.note }
        }
        show(new)
        for comment in all where comment.isHeld && !held.contains(comment.id) && comment.reply != nil { comment.stage = .answered }
        drop { $0.isHeld && !held.contains($0.id) }
    }

    /// The agent has a message, with these in it. Others can join the same answer later.
    func begin(
        _ quotes : [MessageQuote],
        in turn  : ConversationTurn,
        of folder: URL?
    ) {
        let own = quotes.filter { $0.anchor != nil }
        turns[turn.id, default: CommentReplies()].listen(for: own)
        var new: [CodeComment] = []
        for quote in own {
            guard let comment = known(quote, in: folder, adding: &new) else { continue }

            comment.stage          = .asked
            comment.reply          = nil
            comment.messageID      = nil
            comment.turnID         = turn.id
            comment.provider       = turn.provider
            comment.conversationID = turn.conversationID
        }
        show(new)
    }

    /// They are in the chat now, in this message.
    func note(_ message: UUID, with quotes: [MessageQuote]) {
        for quote in quotes {
            guard let comment = self[quote.id], comment.messageID == nil else { continue }

            comment.messageID = message
        }
    }

    /// All that a message of the answer says so far.
    func hear(
        _ text    : String,
        in message: UUID,
        of turn   : UUID,
        goesOn    : Bool
    ) {
        guard turns[turn] != nil else { return }

        turns[turn]?.hear(text, in: message, goesOn: goesOn)
        guard let replies = turns[turn] else { return }

        for comment in all where comment.turnID == turn {
            let reply = replies.reply(to: comment.id)
            guard reply != comment.reply else { continue }

            comment.reply     = reply
            comment.messageID = replies.message(for: comment.id) ?? comment.messageID
        }
    }

    /// The answer is over, whole or not.
    func end(_ turn: UUID, as stage: CodeComment.Stage) {
        guard turns.removeValue(forKey: turn) != nil else { return }

        for comment in all where comment.turnID == turn {
            comment.turnID = nil
            if comment.isAnswering { comment.stage = stage }
        }
    }

    /// The chat is gone, with all that was said in it.
    func forget(_ conversationID: UUID) {
        drop { $0.conversationID == conversationID }
    }

    private func known(
        _ quote   : MessageQuote,
        in folder : URL?,
        adding new: inout [CodeComment]
    ) -> CodeComment? {
        if let known = self[quote.id] { return known }
        guard let folder, let comment = CodeComment(quote, in: folder) else { return nil }

        all.append(comment)
        new.append(comment)
        return comment
    }
}
#endif
