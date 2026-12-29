import CryptoKit
import Foundation

/// The changed lines of one file made ready to show: one text, what each of its lines is, and its colours.
nonisolated struct DiffDocument: Sendable, Equatable {

    struct Line: Sendable, Equatable {

        let kind  : GitFilePatch.Line.Kind
        let number: Int?
        /// In the document's text, without the line's end.
        let range : NSRange
        /// What stands in place of the lines left out before the next ones.
        var label = ""
    }

    /// More than anyone reads here, and little enough to lay out as one text.
    static let maximumLines  = 3_000
    static let maximumLength = 1_000

    let path    : String
    let text    : String
    let lines   : [Line]
    let tokens  : [CodeToken]
    /// The lines of each hunk, in the order of the patch's. The last ones may not have fit.
    let hunks   : [Range<Int>]
    /// How many lines did not fit.
    let leftOver: Int

    var language: String? {
        let kind = (path as NSString).pathExtension.lowercased()
        return kind.isEmpty ? nil : kind
    }

    init(path: String, patch: GitFilePatch) {
        self.path = path
        let shown = patch.lines.prefix(Self.maximumLines)
        let isOne = patch.lines.count { $0.kind == .hunk } < 2
        leftOver  = patch.lines.count - shown.count + patch.leftOver

        var text  = ""
        var lines : [Line] = []
        var length = 0
        var last   = 0
        for (index, line) in shown.enumerated() {
            if line.kind == .hunk {
                let next    = patch.lines.dropFirst(index + 1).first { $0.kind != .deletion && $0.kind != .hunk }?.number
                let skipped = next.map { $0 - last - 1 } ?? 0
                // Nothing is left out before a file's own start. One hunk of several still has its line, to be reviewed on.
                if index == 0, skipped <= 0, isOne { continue }

                let count = skipped == 1 ? "1 unchanged line" : "\(skipped) unchanged lines"
                lines.append(Line(
                    kind  : .hunk,
                    number: nil,
                    range : NSRange(location: length, length: 0),
                    label : [skipped > 0 ? count : index == 0 ? "Start of the file" : "", line.text].filter { !$0.isEmpty }.joined(separator: "  ·  ")
                ))
            } else {
                let words = Self.shown(line.text)
                let size  = (words as NSString).length
                lines.append(Line(kind: line.kind, number: line.number, range: NSRange(location: length, length: size)))
                text   += words
                length += size
                if line.kind != .deletion { last = line.number ?? last }
            }
            text   += "\n"
            length += 1
        }
        self.text  = text
        self.lines = lines
        hunks      = lines.indices.split { lines[$0].kind == .hunk }.map { $0.startIndex ..< $0.endIndex }
        tokens     = Self.tokens(in: text, lines: lines, language: (path as NSString).pathExtension.lowercased())
    }

    /// A line that is one line to the text system too, and not longer than anyone reads.
    private static func shown(_ line: String) -> String {
        var words = line.hasSuffix("\r") ? String(line.dropLast()) : line
        if words.contains(where: \.isNewline) { words = String(words.map { $0.isNewline ? " " : $0 }) }
        return words.count > maximumLength ? words.prefix(maximumLength) + "…" : words
    }

    /// The colours, one stretch of lines at a time: what a stretch opens and does not close stays in it.
    private static func tokens(in text: String, lines: [Line], language: String) -> [CodeToken] {
        guard !language.isEmpty else { return [] }

        let whole = text as NSString
        return lines.split { $0.kind == .hunk }.flatMap { part -> [CodeToken] in
            guard let first = part.first, let last = part.last else { return [] }

            let range = NSRange(location: first.range.location, length: NSMaxRange(last.range) - first.range.location)
            return CodeTokenizer.tokens(in: whole.substring(with: range), language: language).map { token in
                CodeToken(range: NSRange(location: token.range.location + range.location, length: token.range.length), kind: token.kind)
            }
        }
    }

    // MARK: Lines

    /// The line a character is in.
    func line(at character: Int) -> Int? {
        var low  = 0
        var high = lines.count
        while low < high {
            let middle = (low + high) / 2
            if NSMaxRange(lines[middle].range) < character { low = middle + 1 } else { high = middle }
        }
        return low < lines.count ? low : nil
    }

    /// The lines around `line` with nothing left out between them, as Git gives them together.
    func hunk(around line: Int) -> Range<Int>? {
        hunks.first { $0.contains(line) }
    }

    func text(of line: Line) -> String {
        (text as NSString).substring(with: line.range)
    }

    func range(of lines: Range<Int>) -> NSRange {
        guard let first = self.lines[lines].first, let last = self.lines[lines].last else { return NSRange(location: 0, length: 0) }

        return NSRange(location: first.range.location, length: NSMaxRange(last.range) - first.range.location)
    }

    // MARK: Pieces

    /// Some of the text as a piece for the message being written. Words of one line go as they are. Of more lines,
    /// those that are all of a kind go as code, and others as a change, each line with its sign.
    func piece(of range: NSRange, isWhole: Bool = false) -> MessageQuote? {
        let taken = lines.filter { line in
            line.kind != .hunk && line.range.location < NSMaxRange(range) && NSMaxRange(line.range) >= range.location
                // Not one the selection only touches the start or the end of.
                && (NSIntersectionRange(line.range, range).length > 0 || line.range.length == 0)
        }
        guard let first = taken.first, range.length > 0 else { return nil }

        let whole   = text as NSString
        let numbers = taken.filter { $0.kind != .deletion }.compactMap(\.number)
        let place   = numbers.first.map { start in
            numbers.count > 1 ? ":\(start)-\(numbers[numbers.count - 1])" : ":\(start)"
        } ?? ""
        let words: String
        var language = language
        if taken.count == 1, !isWhole {
            words = whole.substring(with: NSIntersectionRange(first.range, range))
        } else if !isWhole, taken.allSatisfy({ $0.kind == first.kind }) {
            words = taken.map { whole.substring(with: $0.range) }.joined(separator: "\n")
        } else {
            language = "diff"
            words    = taken.map { line in
                let sign = switch line.kind {
                case .addition: "+"
                case .deletion: "-"
                default:        " "
                }
                return sign + whole.substring(with: line.range)
            }.joined(separator: "\n")
        }
        guard !words.allSatisfy(\.isWhitespace) else { return nil }

        return MessageQuote(
            messageID: Self.id(of: path),
            authorID : Self.id(of: path),
            text     : words,
            kind     : .code(language: language, file: path + place)
        )
    }

    /// What stands for an empty line, which no words of its own can.
    func blankPiece(at line: Line) -> MessageQuote {
        MessageQuote(
            messageID: Self.id(of: path),
            authorID : Self.id(of: path),
            text     : line.number.map { "line \($0)" } ?? "empty line",
            kind     : .code(language: nil, file: path + (line.number.map { ":\($0)" } ?? ""))
        )
    }

    /// The same each time, so that the same lines are not taken twice.
    private static func id(of path: String) -> UUID {
        Insecure.MD5.hash(data: Data(path.utf8)).withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }
}
