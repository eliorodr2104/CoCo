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
        /// A step's command and what it printed, `index` its step.
        case toolOutput(index: Int)
        case attachments(AttachmentShelf)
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

    init(id: ID = ID(offset: 0, part: 0), kind: Kind) {
        self.id = id
        self.kind = kind
    }

    var length: Int { (string as NSString).length }

    var isCompleteCode: Bool { kind.isCompleteCode }

    /// Whether it has a Copy button of its own.
    var isCopyable: Bool {
        if case .toolOutput = kind { true } else { isCompleteCode }
    }

    /// What reads better on a ground of its own among the words around it.
    struct InlineSurface: Hashable {
        let range : NSRange
        let isFile: Bool
    }

    /// The inline code and the files' chips of a block of prose, each whole.
    var inlineSurfaces: [InlineSurface] {
        switch kind {
        case .text, .heading, .quote, .table: break
        default: return []
        }
        var surfaces: [InlineSurface] = []
        var link: String?
        for run in runs {
            let isFile: Bool
            switch run.role {
            case .file, .filePlace:    isFile = true
            case .code, .codeOnAccent: isFile = false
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
        fileIconExtension: String? = nil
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
                fileIconExtension: fileIconExtension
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
        // A thought is read whole where its line is opened.
        case .toolStep where runs.first?.role == .toolThought: break
        case .toolSummary, .toolStep: Self.applySingleLine(to: result)
        case .toolOutput: Self.applyHangingIndents(to: result, style: style)
        default: break
        }
        return result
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

    static let codeTabColumns = 4
    static let codeHangColumns = 2
    static let codeHangLimitColumns = 24

    private static func applyHangingIndents(to text: NSMutableAttributedString, style: TranscriptStyle) {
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
            paragraph.lineSpacing = style.codeLineSpacing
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
}
#endif
