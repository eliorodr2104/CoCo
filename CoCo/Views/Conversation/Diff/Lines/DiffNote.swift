import Foundation

/// What the person writes about some changed lines, before it goes into a message.
nonisolated struct DiffNote: Sendable, Equatable, Identifiable {

    let id = UUID()
    let comparison: GitComparison
    let path      : String
    /// The lines it is about, as they were when it was begun.
    let piece     : MessageQuote
    /// The last of those lines, under which it stands.
    let kind      : GitFilePatch.Line.Kind
    let number    : Int?
    let line      : String

    var text = ""

    init?(on lines: Range<Int>, of document: DiffDocument, in comparison: GitComparison) {
        guard document.lines.indices.contains(lines.lowerBound), document.lines.indices.contains(lines.upperBound - 1),
              document.lines[lines.upperBound - 1].kind != .hunk else { return nil }

        let last   = document.lines[lines.upperBound - 1]
        self.comparison = comparison
        path       = document.path
        kind       = last.kind
        number     = last.number
        line       = document.text(of: last)
        // An empty line is nothing to take, but there may be something to say about it.
        piece      = document.piece(of: document.range(of: lines)) ?? document.blankPiece(at: last)
    }

    var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isBlank    : Bool { trimmedText.isEmpty }

    /// Where its lines are, for a piece that stands among the words and does not say it itself.
    var place: String {
        guard PromptPieces.isInline(piece), case .code(_, let file?) = piece.kind else { return "" }

        return kind == .deletion ? " removed from \(path)" : " in \(file)"
    }

    /// The line of `document` it goes under: the same one, wherever it moved, or else the nearest to where it was.
    func line(in document: DiffDocument) -> Int? {
        let lines = document.lines.indices.filter { document.lines[$0].kind != .hunk }
        let same  = lines.filter {
            document.lines[$0].kind == kind && document.lines[$0].range.length == (line as NSString).length
                && document.text(of: document.lines[$0]) == line
        }
        func distance(_ index: Int) -> Int { abs((document.lines[index].number ?? 0) - (number ?? 0)) }
        return (same.isEmpty ? lines : same).min { distance($0) < distance($1) }
    }
}
