#if os(macOS)
import Foundation

/// The comments on the files' lines, which go through the chat as any quote does.
extension ConversationViewModel {

    func wireComments() {
        comments.onSend = { [weak self] in self?.send($0) }
        comments.onBatch = { [weak self] in self?.composer.saveQuote($0) }
        comments.onRemove = { [weak self] in self?.composer.removeQuote(id: $0) }
        comments.onOpenLink = { [weak self] in self?.transcript.openLink($0) }
        transcript.onOpenComment = { [weak self] in self?.reveal($0) }
        comments.onSendBatch = { [weak self] in
            guard let self else { return }

            send(composer.takeComments())
        }
    }

    /// Sends comments in a message of their own. What is being written in the composer stays there.
    private func send(_ quotes: [MessageQuote]) {
        guard let first = quotes.first else { return }

        if transcript.isEmpty, !composer.isAnswering { onFirstMessage?(conversationID, first.note ?? "") }
        send(QueuedDraft(text: "", quotes: quotes, modelSelection: composer.modelSelection))
    }

    /// Has the comments be where they are in the messages that are not sent. What changes at once, as when one of those
    /// goes, is looked at once it is done.
    func followComments() {
        guard !isFollowingComments else { return }

        isFollowingComments = true
        Task { [weak self] in
            guard let self else { return }

            isFollowingComments = false
            comments.follow(
                drafted: composer.draftQuotes,
                waiting: (composer.waitingSteered + composer.queue).flatMap(\.quotes),
                in     : workingDirectoryProvider?(conversationID)
            )
        }
    }
}
#endif
