#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// An answer that comes in bit by bit under the lines it is on: what there is to see at each moment of that, and not only
/// once it is all there.
@MainActor
@Suite("Comment growth", .serialized, .timeLimit(.minutes(1)))
final class CommentGrowthTests: EditorBench {

    /// Has all that takes more room before it is whole: a link to a file, and the number of an item without its words.
    private static let answer = """
        It is there because [ConversationViewModel.swift](/Users/someone/Projects/active/CoCo/Views/Conversation/ConversationViewModel.swift#L1498) asks for it.

        1. The first event starts the task
        2. The second one cancels it, and `isCurrent` drops **whatever it still had to say**

        ```swift
        guard let anchor = visibleAnchor() else { return }
        ```

        Only the last one gets to [finish](/Users/someone/Projects/active/CoCo/Views/Conversation/Transcript/TranscriptController+Applying.swift#L210).
        """

    private let comments = CodeComments()
    private let turn     = ConversationTurn(conversationID: UUID(), provider: .claudeCode)
    private let message  = UUID()
    /// Nobody else keeps it.
    private var document : EditorDocument?

    /// A comment on the first line, with the agent at it.
    private func ask(in folder: ProjectFolder) async throws -> (comment: CodeComment, surface: CodeEditorSurface) {
        let (document, surface) = try await editor(of: Self.lines, in: folder, comments: comments)
        self.document = document
        place(surface)
        document.comment()
        let comment = try #require(comments.all.first)
        comment.words = "Why?"
        await comments.send(comment)
        comments.begin([comment.quote], in: turn, of: folder.root)
        return (comment, surface)
    }

    /// The answer as it is on screen.
    private func row(in surface: CodeEditorSurface) -> TranscriptRowView? { views(TranscriptRowView.self, in: surface).first }

    private func shows(_ text: String?, in surface: CodeEditorSurface) -> Bool {
        guard let text, case .assistantReply(text, _) = row(in: surface)?.row?.item.kind else { return false }

        return true
    }

    /// Has the answer come in by a few letters and after each word, and all of that drawn.
    private func answer(_ comment: CodeComment, in surface: CodeEditorSurface, _ look: () -> Void) async throws {
        let letters = Array(Self.answer)
        for count in 1...letters.count where count.isMultiple(of: 6) || count == letters.count || letters[count].isWhitespace {
            comments.hear(String(letters.prefix(count)), in: message, of: turn.id, goesOn: true)
            try await wait {
                look()
                return shows(comment.reply, in: surface)
            }
        }
    }

    @Test("At every moment the card is as high as what is in it, and the lines under it begin where it ends. Those never go up again while there is more to come")
    func staysTogether() async throws {
        let folder = try ProjectFolder()
        let (comment, surface) = try await ask(in: folder)
        // Wait for the card's PaperPeel open animation to finish before measuring vertical stability during streaming.
        let started = ContinuousClock.now
        var settledPlace: CGFloat?
        var settledSince = ContinuousClock.now
        try await wait {
            window.layoutIfNeeded()
            guard let card = views(NSHostingView<EditorCommentCard>.self, in: surface).first.map({ place(of: $0, in: surface) }),
                  let dots = views(CommentDots.Row.self, in: surface).first.map({ place(of: $0, in: surface) }) else {
                return false
            }
            let current = dots.minY - card.minY
            if current != settledPlace {
                settledPlace = current
                settledSince = .now
            }
            return started.duration(to: .now) >= .milliseconds(400) && settledSince.duration(to: .now) >= .milliseconds(150)
        }
        var places: Set<CGFloat> = [], gaps: Set<CGFloat> = [], ends: [CGFloat] = []
        /// What is drawn after one layout, before anybody else has a turn.
        func look() {
            window.layoutIfNeeded()
            guard let card = views(NSHostingView<EditorCommentCard>.self, in: surface).first.map({ place(of: $0, in: surface) }),
                  // They are beside the words that say what the agent does, over the answer.
                  let dots = views(CommentDots.Row.self, in: surface).first.map({ place(of: $0, in: surface) }),
                  let next = try? top(of: 2, in: surface) else { return }

            places.insert(dots.minY - card.minY)
            gaps.insert(next - card.maxY)
            ends.append(card.maxY)
        }
        try await answer(comment, in: surface, look)
        #expect(places.count == 1, "The dots were at \(places.sorted()) in the card")
        #expect(gaps == [0])
        #expect(ends == ends.sorted())
        // Line by line, until it scrolls.
        #expect(Set(ends).count > 8)
        let most = try #require(ends.last)

        comments.hear(Self.answer, in: message, of: turn.id, goesOn: false)
        comments.end(turn.id, as: .answered)
        try await wait {
            window.layoutIfNeeded()
            return shows(Self.answer, in: surface) && views(CommentDots.Row.self, in: surface).isEmpty
        }
        #expect(try top(of: 2, in: surface) <= most)
    }

    @Test("What is in sight stays where it is as an answer comes in over it")
    func staysInSight() async throws {
        let folder = try ProjectFolder()
        let (comment, surface) = try await ask(in: folder)
        window.layoutIfNeeded()
        // The card is over the top then, and the first lines after it.
        surface.canvas.scroll(CGPoint(x: 0, y: try top(of: 6, in: surface)))
        var places: Set<CGFloat> = []
        try await answer(comment, in: surface) {
            window.layoutIfNeeded()
            if let place = try? place(of: 10, in: surface) { places.insert(place) }
        }
        #expect(places.count == 1, "The line was at \(places.sorted())")
        #expect(try top(of: 2, in: surface) > 300)
    }

    @Test("Words that come in fade in on the colour of the card, and not on the chat’s")
    func fades() async throws {
        let folder = try ProjectFolder()
        let (comment, surface) = try await ask(in: folder)
        for text in ["Because", "Because one is not enough."] {
            comments.hear(text, in: message, of: turn.id, goesOn: true)
            try await wait {
                window.layoutIfNeeded()
                return shows(comment.reply, in: surface)
            }
        }
        let cover  = try #require(views(ArrivalFadeView.self, in: surface).first)
        let colors = (cover.layer?.sublayers?.first as? CAGradientLayer)?.colors as? [CGColor]
        var card : CGColor?, chat: CGColor?
        cover.effectiveAppearance.performAsCurrentDrawingAppearance {
            card = NSColor(named: CoCoTheme.graphite.surfaceColorName)?.cgColor
            chat = NSColor(named: CoCoTheme.graphite.groundColorName)?.cgColor
        }
        #expect(card != nil && card != chat)
        #expect(colors?.last == card)
    }
}
#endif
