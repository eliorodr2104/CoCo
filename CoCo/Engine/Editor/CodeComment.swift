#if os(macOS)
import Foundation
import Observation

/// What a person says of some lines of a file, with what is answered.
///
/// It goes to the agent as any quote does, in a message of the chat: the one that is being written, or one that waits.
/// Once the agent has it, what that says of it comes here as well.
@Observable
@MainActor
final class CodeComment: Identifiable {

    enum Stage: Hashable {
        /// It is nowhere but here yet.
        case new
        /// In the message that is being written.
        case batched
        /// In one that waits for the agent to be done.
        case waiting
        /// The agent has it.
        case asked
        /// Nothing more will come.
        case answered
        case stopped
        case failed
    }

    let id    : UUID
    /// Of the project, written in the one way that can be compared. Where the file is in it, the anchor says.
    let folder: URL
    /// The lines as they were when it was written: what is there now is compared with that.
    let code  : String

    /// The lines as they are by now, or as they were once most of that is gone.
    private(set) var text  : String
    private(set) var anchor: CodeAnchor
    /// The person's own words.
    var note  : String?

    var stage = Stage.new

    /// What is in the field while it is written, for the first time or again.
    var words = ""
    var isWriting = false
    /// Goes up to have the field take the keyboard.
    private(set) var focusRequest = 0
    /// Whether its card can be seen. What moves there rests as long as it can't.
    var isInSight = false

    /// What the agent said of it so far. Nil for nothing, or for nothing that is only of this.
    var reply         : String?
    /// Where the answer is in the chat, or else the message it went with.
    var messageID     : UUID?
    var provider      : ModelProvider?
    var conversationID: UUID?
    /// The answer it listens to.
    @ObservationIgnored
    var turnID        : UUID?

    /// Its characters in the text of the file, while that is open. Nil until it was looked for in it.
    @ObservationIgnored
    var range: NSRange?

    /// One that is begun on some lines.
    init(
        on code  : String,
        at anchor: CodeAnchor,
        in folder: URL,
        range    : NSRange
    ) {
        self.id     = UUID()
        self.folder = folder.standardizedFileURL
        self.code   = code
        self.text   = code
        self.anchor = anchor
        self.range  = range
        isWriting   = true
    }

    /// One that is in a message already.
    init?(_ quote: MessageQuote, in folder: URL) {
        guard let anchor = quote.anchor else { return nil }

        self.id     = quote.id
        self.folder = folder.standardizedFileURL
        self.code   = quote.text
        self.text   = quote.text
        self.anchor = anchor
        self.note   = quote.note
    }

    /// What a message has of it.
    var quote: MessageQuote { MessageQuote(id: id, on: text, at: anchor, note: note) }

    /// Whether nothing is in the field that could be said.
    var isBlank: Bool { !words.contains { !$0.isWhitespace } }

    /// Whether something is in it that would be lost with it.
    var isChanged: Bool { note.map { $0 != words } ?? !isBlank }

    /// Whether the agent is at it.
    var isAnswering: Bool { stage == .asked }

    /// Whether it goes with a message that is not sent yet.
    var isHeld: Bool { stage == .batched || stage == .waiting }

    func takeKeyboard() { focusRequest += 1 }

    /// It was looked for in the text as that is now.
    func move(to place: Place) {
        range = place.range
        guard place.text != text || place.anchor != anchor else { return }

        text   = place.text
        anchor = place.anchor
    }

    /// Where its lines are in a text, and what they say.
    nonisolated struct Place: Sendable {

        let range : NSRange
        let text  : String
        let anchor: CodeAnchor
    }
}
#endif
