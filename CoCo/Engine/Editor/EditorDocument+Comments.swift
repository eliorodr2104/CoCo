#if os(macOS)
import CryptoKit
import Foundation

/// What was said of the lines. It stays on them as the text changes, whoever changes it.
///
/// At each edit it only goes along with the characters around it. What became of the lines is looked at once nothing was
/// typed for a moment, and before a message with a comment goes, away from the main actor.
extension EditorDocument {

    /// How long nothing is typed before that.
    private static let pause: Duration = .milliseconds(300)

    /// Whether something can be said of its lines.
    var takesComments: Bool { comments != nil && phase == .open && !isPreview }

    /// Whether a comment is on this file.
    func holds(_ comment: CodeComment) -> Bool {
        comment.anchor.path == file?.relativePath && comment.folder == project
    }

    private var ownComments: [CodeComment] { comments?.all.filter(holds) ?? [] }

    /// Those that were found in the text, and the lines each is on.
    var placedComments: [(comment: CodeComment, range: NSRange)] {
        ownComments.compactMap { comment in comment.range.map { (comment, $0) } }
    }

    // MARK: Writing one

    /// Has the person write of the lines with some characters, or else of those that are selected.
    func comment(on range: NSRange? = nil) {
        guard takesComments, let comments, let file, let surface else { return }

        let range = range ?? surface.selection
        // The menu it was chosen from stays open while others write, and may have been on lines there are no more.
        guard range.upperBound <= storage.length else { return }

        onWork()
        let place   = storage.mutableString.lineRange(for: range)
        let writing = ownComments.filter(\.isWriting)
        if let known = writing.first(where: { $0.range == place }) {
            known.takeKeyboard()
        } else {
            // One that was begun, and left without a word, is not in the way of this.
            for comment in writing where comment.stage == .new && comment.isBlank { comments.cancel(comment) }
            let lines   = lines(of: place)
            let comment = CodeComment(
                on   : Self.snippet(storage.mutableString.substring(with: place)),
                at   : CodeAnchor(
                    path    : file.relativePath,
                    lines   : lines.lowerBound + 1...max(lines.upperBound, lines.lowerBound + 1),
                    baseHash: ""
                ),
                in   : folder,
                range: place
            )
            comments.add(comment)
            comment.takeKeyboard()
        }
        surface.show(place)
    }

    /// Has the keyboard go back to the text once a comment is written, or not to be. What was selected for one that is
    /// said is not any more: the next key would take its place.
    func leaveComment(isSaid: Bool) {
        if isSaid, let surface { surface.select(NSRange(location: surface.selection.location, length: 0)) }
        takeKeyboard()
    }

    // MARK: Where they are

    /// Others came, or some went.
    func showComments() {
        surface?.showCards()
        guard ownComments.contains(where: { $0.range == nil }) else { return }

        Task { await placeComments() }
    }

    /// Finds those there are for a file that was just opened: its text may be another one than they were written on.
    func showOwnComments() {
        guard !isPreview, let comments else { return }

        for comment in ownComments { comment.range = nil }
        comments.attach(self)
    }

    func moveComments(over edited: NSRange, by delta: Int) {
        let own = ownComments
        guard !own.isEmpty else { return }

        for comment in own { comment.range = comment.range?.moved(over: edited, by: delta) }
        placing?.cancel()
        placing = Task { [weak self] in
            do { try await Task.sleep(for: Self.pause) } catch { return }

            await self?.placeComments()
        }
    }

    /// Looks for the lines of each in the text as it is now.
    func placeComments() async {
        // Typing goes on meanwhile.
        for _ in 0..<8 {
            let own = ownComments
            guard phase == .open, !own.isEmpty else { return }

            let revision = revision
            let found    = await Self.places(of: own.map { ($0.id, $0.code, $0.anchor, $0.range) }, in: storage.snapshot)
            guard self.revision == revision else { continue }

            var isMoved = false
            for comment in own {
                guard let place = found[comment.id] else { continue }

                isMoved = isMoved || comment.range != place.range
                let old = comment.quote
                comment.move(to: place)
                // The message that is being written has it with other lines.
                if comment.stage == .batched, comment.quote != old { comments?.onBatch(comment.quote) }
            }
            if isMoved { surface?.showCards() }
            return
        }
    }

    @concurrent
    nonisolated private static func places(
        of asked: [(id: UUID, code: String, anchor: CodeAnchor, range: NSRange?)],
        in text : String
    ) async -> [UUID: CodeComment.Place] {
        let lines  = TextLines(text)
        let string = text as NSString
        let hash   = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
        return asked.reduce(into: [:]) { places, one in
            let place = CommentPlace(of: one.code, near: one.range ?? lines.characters(of: one.anchor.lines), in: string)
            var anchor = one.anchor
            if place.isOutdated {
                // They were on these lines last, and said this.
                anchor.isOutdated = true
            } else {
                anchor = CodeAnchor(path: anchor.path, lines: lines.numbers(of: place.range), baseHash: hash)
            }
            places[one.id] = CodeComment.Place(
                range : place.range,
                text  : place.isOutdated ? one.code : snippet(string.substring(with: place.range)),
                anchor: anchor
            )
        }
    }

    /// Some lines as a message has them: without the break after the last, and not without end.
    nonisolated private static func snippet(_ lines: String) -> String {
        String((lines.last?.isNewline == true ? lines.dropLast() : lines[...]).prefix(20_000))
    }
}
#endif
