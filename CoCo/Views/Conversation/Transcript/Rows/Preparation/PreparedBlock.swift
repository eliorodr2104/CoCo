#if os(macOS)
import AppKit

/// One measurable, cacheable block inside a transcript row.
nonisolated struct PreparedBlock: Sendable, Hashable {

    enum Kind: Sendable, Hashable {
        case text
        case heading(level: Int)
        case quote
        /// `file` is the file the code is from, when the agent said.
        case code(language: String?, file: String? = nil, isComplete: Bool)
        case table(Table)
        case rule
        case toolSummary
        /// One line of an opened tool line, `index` its step.
        case toolStep(index: Int)
        /// A step's command in a box of its own, `index` its step, as in all that follow.
        case toolCommand(index: Int)
        /// The box of what came of it: how it went, what it printed or what Git said shown rather than quoted,
        /// and what sums it up. Any but the first can be missing.
        case toolHeader(index: Int)
        case toolOutput(index: Int)
        case git(index: Int)
        case toolFooter(index: Int)
        /// What can be done about a step that failed, in the last band of its box. It has buttons and no words.
        case toolActions(index: Int)
        case attachments(AttachmentShelf)
        case planHeader
        /// A step's title: one line, or all of it with the step open.
        case planStep(index: Int, isOpen: Bool)
        /// What an open step says besides.
        case planDetail(index: Int)
        /// A notice's few words, centred. A change of model is one line on a ground of its own.
        case notice(isChange: Bool)
    }

    struct ID: Sendable, Hashable {
        let offset: Int
        let part: Int

        init(offset: Int, part: Int) {
            self.offset = offset
            self.part = part
        }
    }

    struct Table: Sendable, Hashable {
        enum Alignment: Sendable, Hashable { case leading, center, trailing }

        struct Cell: Sendable, Hashable {
            let row: Int
            let column: Int
            let range: NSRange
        }

        let alignments: [Alignment]
        var cells: [Cell] = []
    }

    var id: ID
    private(set) var kind: Kind
    private(set) var string: String = ""
    private(set) var runs: [PreparedText.Run] = []
    /// The commits its lines are, drawn beside them.
    let graph: GitGraph?

    init(id: ID = ID(offset: 0, part: 0), kind: Kind, graph: GitGraph? = nil) {
        self.id = id
        self.kind = kind
        self.graph = graph
    }

    var length: Int { (string as NSString).length }

    var isCompleteCode: Bool { kind.isCompleteCode }

    /// Whether it has a Copy button of its own.
    var isCopyable: Bool {
        switch kind {
        case .toolCommand, .toolHeader: true
        default: isCompleteCode
        }
    }

    /// Whether each of its lines ends in dots where the room for it does, so there are as many of them at any width.
    var isCut: Bool {
        switch kind {
        case .toolSummary, .toolHeader, .toolFooter, .git, .planHeader, .planStep(_, false): true
        // A thought is read whole where its line is opened.
        case .toolStep: runs.first?.role != .toolThought
        default: false
        }
    }

    /// What reads better on a ground of its own among the words around it.
    struct InlineSurface: Hashable {
        let range : NSRange
        let isFile: Bool
    }

    /// The inline code and the files' chips of a block of prose, each whole.
    var inlineSurfaces: [InlineSurface] {
        switch kind {
        case .text, .heading, .quote, .table, .toolHeader, .git: break
        default: return []
        }
        var surfaces: [InlineSurface] = []
        var link: String?
        for run in runs {
            let isFile: Bool
            switch run.role {
            case .file, .filePlace:    isFile = true
            case .code, .codeOnAccent, .gitBranch: isFile = false
            default: continue
            }
            if isFile, let last = surfaces.last, last.isFile, link == run.link, NSMaxRange(last.range) == run.range.location {
                surfaces[surfaces.count - 1] = InlineSurface(range: NSUnionRange(last.range, run.range), isFile: true)
            } else {
                surfaces.append(InlineSurface(range: run.range, isFile: isFile))
            }
            link = run.link
        }
        return surfaces
    }

    mutating func append(
        _ string: String,
        role: PreparedText.Role,
        traits: PreparedText.Traits = [],
        link: String? = nil,
        indent: Int = 0,
        hangs: Bool = false,
        fileIconExtension: String? = nil,
        icon: RowIcon? = nil
    ) {
        let added = (string as NSString).length
        guard added > 0 else { return }
        let range = NSRange(location: length, length: added)
        self.string += string
        runs.append(
            PreparedText.Run(
                range: range,
                role: role,
                traits: traits,
                link: link,
                indent: indent,
                hangs: hangs,
                fileIconExtension: fileIconExtension,
                icon: icon
            )
        )
    }

    /// `info` is what the fence says after its backticks.
    static func code(_ source: String, language info: String?, isComplete: Bool) -> PreparedBlock {
        let info     = CodeFenceInfo(info)
        let language = info.language
        var block = PreparedBlock(kind: .code(language: language, file: info.file, isComplete: isComplete))
        block.string = source
        let length = (source as NSString).length
        var runs: [PreparedText.Run] = []
        var cursor = 0
        for token in CodeTokenizer.tokens(in: source, language: language) {
            if token.range.location > cursor {
                runs.append(
                    PreparedText.Run(
                        range: NSRange(location: cursor, length: token.range.location - cursor),
                        role: .code
                    )
                )
            }
            runs.append(PreparedText.Run(range: token.range, role: .syntax(token.kind)))
            cursor = NSMaxRange(token.range)
        }
        if length > cursor {
            runs.append(
                PreparedText.Run(
                    range: NSRange(location: cursor, length: length - cursor),
                    role: .code
                )
            )
        }
        block.runs = runs
        return block
    }

    mutating func addCell(row: Int, column: Int, range: NSRange) {
        guard case .table(var table) = kind else { return }
        table.cells.append(Table.Cell(row: row, column: column, range: range))
        kind = .table(table)
    }

    func attributed(_ style: TranscriptStyle) -> NSAttributedString {
        let result = NSMutableAttributedString(string: string)
        for run in runs {
            result.addAttributes(PreparedText.attributes(run, style), range: run.range)
        }
        switch kind {
        case .table(let table): Self.applyTable(table, to: result)
        case .code: Self.applyHangingIndents(to: result, style: style)
        case .toolCommand: Self.applyHangingIndents(to: result, style: style, spacing: 4)
        case .toolOutput: Self.applyHangingIndents(to: result, style: style, spacing: 6)
        case .notice(let isChange): Self.applyCentre(to: result, isSingleLine: isChange)
        case .git where graph != nil: Self.applyGraphIndent(to: result, graph: graph)
        case .git: Self.applyGitColumns(to: result, titles: runs.filter { $0.role == .toolTitle }, style: style)
        case _ where isCut: Self.applySingleLine(to: result)
        default: break
        }
        return result
    }

    /// Counts end in the same column and names start in the same one; a line too long ends in dots.
    private static func applyGitColumns(
        to text: NSMutableAttributedString,
        titles : [PreparedText.Run],
        style  : TranscriptStyle
    ) {
        let column    = ("0" as NSString).size(withAttributes: [.font: style.codeFont(ofSize: style.toolPointSize - 1)]).width
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        paragraph.lineSpacing   = 8
        paragraph.tabStops      = [
            NSTextTab(textAlignment: .right, location: 5 * column),
            NSTextTab(textAlignment: .right, location: 11 * column),
            NSTextTab(textAlignment: .left, location: 12.5 * column),
            NSTextTab(textAlignment: .left, location: 19 * column),
        ]
        text.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: text.length))

        // A group's name stands clear of the group above.
        guard let titled = paragraph.mutableCopy() as? NSMutableParagraphStyle else { return }

        titled.paragraphSpacingBefore = 9
        for run in titles where run.range.location > 0 && (text.string as NSString).character(at: run.range.location - 1) == 0x0A {
            text.addAttribute(.paragraphStyle, value: titled, range: (text.string as NSString).paragraphRange(for: run.range))
        }
    }

    private static func applyGraphIndent(to text: NSMutableAttributedString, graph: GitGraph?) {
        let indent    = graph.map(GitGraphMetrics.indent) ?? 0
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode       = .byTruncatingTail
        paragraph.lineSpacing         = 8
        paragraph.firstLineHeadIndent = indent
        paragraph.headIndent          = indent
        text.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: text.length))

        // What a ring is stands clear of the commits.
        guard graph?.hasUnpushed == true, let key = paragraph.mutableCopy() as? NSMutableParagraphStyle else { return }

        key.paragraphSpacingBefore = 8
        text.addAttribute(.paragraphStyle, value: key, range: (text.string as NSString).range(of: RowPreparation.unpushedKey, options: .backwards))
    }

    private static func applySingleLine(to text: NSMutableAttributedString) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        text.addAttribute(
            .paragraphStyle,
            value: paragraph,
            range: NSRange(location: 0, length: text.length)
        )
    }

    private static func applyCentre(to text: NSMutableAttributedString, isSingleLine: Bool) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment     = .center
        paragraph.lineSpacing   = 3
        paragraph.lineBreakMode = isSingleLine ? .byTruncatingTail : .byWordWrapping
        text.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: text.length))
    }

    static let codeTabColumns = 4
    static let codeHangColumns = 2
    static let codeHangLimitColumns = 24

    private static func applyHangingIndents(
        to text: NSMutableAttributedString,
        style  : TranscriptStyle,
        spacing: CGFloat? = nil
    ) {
        let font = style.codeFont()
        let column = (" " as NSString).size(withAttributes: [.font: font]).width
        let source = text.string as NSString
        var start = 0
        while start < source.length {
            let line = source.lineRange(for: NSRange(location: start, length: 0))
            var columns = 0
            var offset = line.location
            while offset < NSMaxRange(line) {
                let unit = source.character(at: offset)
                if unit == 0x20 {
                    columns += 1
                } else if unit == 0x09 {
                    columns += codeTabColumns - columns % codeTabColumns
                } else {
                    break
                }
                offset += 1
            }
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = spacing ?? style.codeLineSpacing
            paragraph.firstLineHeadIndent = 0
            paragraph.headIndent = CGFloat(min(columns, codeHangLimitColumns) + codeHangColumns) * column
            paragraph.tabStops = []
            paragraph.defaultTabInterval = CGFloat(codeTabColumns) * column
            text.addAttribute(.paragraphStyle, value: paragraph, range: line)
            start = NSMaxRange(line)
        }
    }

    private static func applyTable(_ table: Table, to text: NSMutableAttributedString) {
        let grid = NSTextTable()
        grid.numberOfColumns = max(1, table.alignments.count)
        grid.layoutAlgorithm = .automaticLayoutAlgorithm
        grid.collapsesBorders = true
        for cell in table.cells {
            let block = NSTextTableBlock(
                table: grid,
                startingRow: cell.row,
                rowSpan: 1,
                startingColumn: cell.column,
                columnSpan: 1
            )
            block.setWidth(1, type: .absoluteValueType, for: .border)
            block.setBorderColor(.separatorColor)
            block.setWidth(6, type: .absoluteValueType, for: .padding)
            let paragraph = NSMutableParagraphStyle()
            paragraph.textBlocks = [block]
            switch table.alignments.indices.contains(cell.column) ? table.alignments[cell.column] : .leading {
            case .leading: paragraph.alignment = .natural
            case .center: paragraph.alignment = .center
            case .trailing: paragraph.alignment = .right
            }
            let end = min(text.length, NSMaxRange(cell.range) + 1)
            let range = NSRange(location: cell.range.location, length: end - cell.range.location)
            text.addAttribute(.paragraphStyle, value: paragraph, range: range)
        }
    }
}

nonisolated extension PreparedBlock.Kind {

    /// A finished code block: it has a box, and its long lines run past the box's edge instead of wrapping.
    var isCompleteCode: Bool {
        if case .code(_, _, true) = self { true } else { false }
    }

    /// The tool's step it belongs to.
    var step: Int? {
        switch self {
        case .toolStep(let index), .toolCommand(let index), .toolHeader(let index), .toolOutput(let index), .git(let index), .toolFooter(let index), .toolActions(let index): index
        default: nil
        }
    }

    /// Whether it is a part of the box of what came of a step.
    var isOutcome: Bool {
        switch self {
        case .toolHeader, .toolOutput, .git, .toolFooter, .toolActions: true
        default: false
        }
    }
}
#endif
