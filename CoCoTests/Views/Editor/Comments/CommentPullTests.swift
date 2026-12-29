#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// A comment and its answer while an edge beside the editor is pulled, and once it is let go.
@MainActor
@Suite("Comments while an edge is pulled", .serialized, .timeLimit(.minutes(1)))
final class CommentPullTests: EditorBench {

    private typealias Card = NSHostingView<EditorCommentCard>

    private static let answer = "It is there because `compute` asks for it, and nobody else knows what it is for by now.\n\n1. The first\n2. The second"

    private let comments = CodeComments()
    private let turn     = ConversationTurn(conversationID: UUID(), provider: .claudeCode)
    private let message  = UUID()
    /// Nobody else keeps it.
    private var document : EditorDocument?

    /// A comment on the first line, with an answer that goes on.
    private func ask(width: CGFloat, in folder: ProjectFolder) async throws -> (host: CodeEditorHost, surface: CodeEditorSurface) {
        let (document, surface) = try await editor(of: Self.lines, in: folder, comments: comments)
        self.document = document
        let host = place(surface, width: width)
        document.comment()
        let comment = try #require(comments.all.first)
        comment.words = "Why?"
        await comments.send(comment)
        comments.begin([comment.quote], in: turn, of: folder.root)
        comments.hear(Self.answer, in: message, of: turn.id, goesOn: true)
        try await wait { isMade(for: Self.answer, in: surface, asWideAs: replyWidth(in: surface)) }
        return (host, surface)
    }

    private func card(in surface: CodeEditorSurface) throws -> Card { try #require(views(Card.self, in: surface).first) }

    /// What the answer is to be wrapped for.
    private func replyWidth(in surface: CodeEditorSurface) -> CGFloat { ((try? card(in: surface))?.rootView.boxWidth ?? 0) - 40 }

    /// Whether the answer says this, wrapped for a width, and the lines under it begin where its card ends.
    private func isMade(for text: String, in surface: CodeEditorSurface, asWideAs width: CGFloat) -> Bool {
        window.layoutIfNeeded()
        guard let row = views(TranscriptRowView.self, in: surface).first?.made, case .assistantReply(text, _) = row.item.kind else { return false }

        return row.geometry.rowWidth - 2 * RowGeometry.columnMargin == width
    }

    private func pull(_ host: CodeEditorHost, to width: CGFloat) {
        host.setFrameSize(NSSize(width: width, height: host.frame.height))
        window.layoutIfNeeded()
    }

    @Test("Lines are wrapped for no more than there is, and anew only at every 16th point while an edge is pulled")
    func wraps() {
        #expect(CommentReplyView.wrap(333, isPulled: false) == 333)
        #expect([336, 340, 351.5].map { CommentReplyView.wrap($0, isPulled: true) } == [336, 336, 336])
        #expect(CommentReplyView.wrap(10, isPulled: true) == 10)
    }

    @Test("At each width the card reaches to the edge and the next line begins where it ends. Let go, it is as it is to be at once")
    func follows() async throws {
        let folder = try ProjectFolder()
        let (host, surface) = try await ask(width: 420, in: folder)
        host.viewWillStartLiveResize()
        for width in stride(from: CGFloat(412), through: 340, by: -8) {
            pull(host, to: width)
            let card = try card(in: surface)
            #expect(card.rootView.isPulled)
            #expect(card.frame.width == host.frame.width)
            #expect(card.rootView.boxWidth == EditorCommentCard.boxWidth(in: width, inset: card.rootView.inset))
            #expect(try top(of: 2, in: surface) == place(of: card, in: surface).maxY)
            // What is in it goes along, though it is not wrapped for that yet.
            let row = try #require(views(TranscriptRowView.self, in: surface).first)
            #expect(row.frame.width - 2 * RowGeometry.columnMargin == replyWidth(in: surface))
        }
        let step = CommentReplyView.wrap(replyWidth(in: surface), isPulled: true)
        #expect(step != replyWidth(in: surface))
        try await wait { isMade(for: Self.answer, in: surface, asWideAs: step) }

        host.viewDidEndLiveResize()
        window.layoutIfNeeded()
        let card = try card(in: surface)
        #expect(!card.rootView.isPulled)
        #expect(card.frame.height == card.fittingSize.height.rounded(.up))
        #expect(try top(of: 2, in: surface) == place(of: card, in: surface).maxY)
        try await wait { isMade(for: Self.answer, in: surface, asWideAs: replyWidth(in: surface)) }
        #expect(card.frame.height == card.fittingSize.height.rounded(.up))
    }

    @Test("An answer goes on coming in while an edge is pulled, and the card has room for all of it")
    func goesOn() async throws {
        let folder = try ProjectFolder()
        let (host, surface) = try await ask(width: 420, in: folder)
        host.viewWillStartLiveResize()
        pull(host, to: 380)
        let height = try card(in: surface).frame.height
        let longer = Self.answer + "\n3. The third\n4. The fourth"
        comments.hear(longer, in: message, of: turn.id, goesOn: true)
        try await wait { isMade(for: longer, in: surface, asWideAs: CommentReplyView.wrap(replyWidth(in: surface), isPulled: true)) }
        let card = try card(in: surface)
        #expect(card.frame.height > height)
        #expect(card.frame.height == card.fittingSize.height.rounded(.up))
        #expect(try top(of: 2, in: surface) == place(of: card, in: surface).maxY)
        host.viewDidEndLiveResize()
        try await wait { isMade(for: longer, in: surface, asWideAs: replyWidth(in: surface)) }
    }

    @Test("As wide as it gets, a card stays as it is and only its ground goes on to the edge")
    func staysAtItsWidest() async throws {
        let folder = try ProjectFolder()
        let (host, surface) = try await ask(width: 900, in: folder)
        host.viewWillStartLiveResize()
        pull(host, to: 910)
        let height = try card(in: surface).frame.height
        for width in [940, 1_000, 880] as [CGFloat] {
            pull(host, to: width)
            let card = try card(in: surface)
            #expect(card.frame.size == CGSize(width: width, height: height))
            #expect(card.rootView.boxWidth == 600)
        }
        host.viewDidEndLiveResize()
    }
}
#endif
