#if os(macOS)
import AppKit

/// A row's prepared text after the content pipeline, with roles instead of fonts/colors so it crosses actors safely.
nonisolated struct PreparedText: Sendable, Hashable {

    enum Role: Sendable, Hashable {
        case body
        case bodyOnAccent
        case caption
        /// What an error says under its title.
        case detail
        case alert
        case heading(level: Int)
        case code
        case codeOnAccent
        case syntax(CodeToken.Kind)
        case toolCaption
        case toolTitle
        case toolTarget
        /// What follows a command's name in a closed line, and the parts of one written whole.
        case toolArguments
        case toolSyntax(CodeToken.Kind)
        /// What went wrong: in words, and in the output's own.
        case toolAlert
        case toolError
        case gitAdded
        case gitRemoved
        case gitBranch
        case toolPlace
        case toolOutput
        case toolThought
        /// A list item's bullet or number.
        case marker
        /// A linked file's chip: its icon and name, then the line it means.
        case file
        case filePlace
        case link
        case destination
        /// A notice's words, the name of the model that comes, and what is in the theme's colour.
        case notice
        case noticeName
        case noticeAccent
        /// Holds the place of the arrow between two models, which is drawn (`drawModelChange`).
        case noticeArrow
    }

    struct Traits: OptionSet, Sendable, Hashable {
        let rawValue: Int
        init(rawValue: Int) { self.rawValue = rawValue }

        static let bold = Traits(rawValue: 1 << 0)
        static let italic = Traits(rawValue: 1 << 1)
        static let strikethrough = Traits(rawValue: 1 << 2)
    }

    struct Run: Sendable, Hashable {
        let range: NSRange
        let role: Role
        var traits: Traits = []
        var link: String?
        var indent: Int = 0
        var hangs: Bool = false
        var fileIconExtension: String? = nil
        var icon: RowIcon? = nil
    }

    private(set) var blocks: [PreparedBlock] = []

    init() {}

    init(_ string: String, role: Role) {
        append(string, role: role)
    }

    init(blocks: [PreparedBlock]) {
        self.blocks = blocks
    }

    mutating func append(_ string: String, role: Role) {
        if blocks.isEmpty { blocks.append(PreparedBlock(kind: .text)) }
        blocks[blocks.count - 1].append(string, role: role)
    }

    var string: String {
        blocks.map(\.string).joined(separator: "\n")
    }

    /// Words of a row as they are copied or spoken: without the characters that hold a chip's icon and padding, or its words together.
    static func plain(_ text: String) -> String {
        guard text.contains("\u{FFFC}") || text.contains("\u{202F}") else { return text }

        return text
            .replacingOccurrences(of: "\u{FFFC}", with: "")
            .replacingOccurrences(of: "\u{202F}", with: "")
            .replacingOccurrences(of: "\u{A0}", with: " ")
    }

    var blockRanges: [NSRange] {
        var location = 0
        return blocks.map { block in
            let length = (block.string as NSString).length
            defer { location += length + 1 }
            return NSRange(location: location, length: length)
        }
    }

    static func attributes(_ run: Run, _ style: TranscriptStyle) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any]
        switch run.role {
        case .bodyOnAccent:
            attributes = [
                .font: style.textFont(ofSize: style.bodyPointSize),
                .foregroundColor: NSColor.labelColor,
            ]
        case .body:
            attributes = [
                .font: style.textFont(ofSize: style.bodyPointSize),
                .foregroundColor: NSColor.labelColor,
            ]
        case .caption:
            attributes = [
                .font: style.textFont(ofSize: style.captionPointSize),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        case .detail:
            attributes = [
                .font: style.textFont(ofSize: style.bodyPointSize - 1),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        case .alert:
            attributes = [
                .font: style.textFont(ofSize: style.bodyPointSize, weight: .semibold),
                .foregroundColor: TranscriptColors.alert,
            ]
        case .heading(let level):
            attributes = [
                .font: style.textFont(ofSize: style.headingPointSize(level: level), weight: level < 3 ? .bold : .semibold),
                .foregroundColor: NSColor.labelColor,
                // Large letters sit too far apart at the spacing of small ones.
                .kern: level < 3 ? -0.3 : 0,
            ]
        case .code, .codeOnAccent:
            attributes = [
                .font: style.codeFont(),
                .foregroundColor: NSColor.labelColor,
            ]
        case .syntax(let kind):
            attributes = [
                .font: style.codeFont(),
                .foregroundColor: TranscriptColors.syntax(kind),
            ]
        case .toolCaption:
            attributes = [
                .font: style.textFont(ofSize: style.toolPointSize),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        case .toolTitle:
            attributes = [
                .font: style.textFont(ofSize: style.toolPointSize, weight: .medium),
                .foregroundColor: NSColor.labelColor,
            ]
        case .toolTarget:
            attributes = [
                .font: style.codeFont(ofSize: style.toolPointSize - 0.5),
                .foregroundColor: NSColor.labelColor,
            ]
        case .toolArguments:
            attributes = [
                .font: style.codeFont(ofSize: style.toolPointSize - 0.5),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        case .toolSyntax(let kind):
            attributes = [
                .font: style.codeFont(ofSize: style.toolPointSize - 0.5),
                .foregroundColor: TranscriptColors.syntax(kind),
            ]
        case .toolAlert:
            attributes = [
                .font: style.textFont(ofSize: style.toolPointSize, weight: .medium),
                .foregroundColor: TranscriptColors.alert,
            ]
        case .toolError:
            attributes = [
                .font: style.codeFont(ofSize: style.toolPointSize - 1),
                .foregroundColor: TranscriptColors.alert,
            ]
        case .gitAdded, .gitRemoved:
            attributes = [
                .font: style.codeFont(ofSize: style.toolPointSize - 1),
                .foregroundColor: run.role == .gitAdded ? TranscriptColors.added : TranscriptColors.alert,
            ]
        case .gitBranch:
            attributes = [
                .font: style.codeFont(ofSize: style.toolPointSize - 1),
                .foregroundColor: NSColor.labelColor,
            ]
        case .toolPlace:
            attributes = [
                .font: style.textFont(ofSize: style.toolPointSize - 1),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        case .toolOutput:
            attributes = [
                .font: style.codeFont(ofSize: style.toolPointSize - 1),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        case .toolThought:
            attributes = [
                .font: style.textFont(ofSize: style.toolPointSize),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        case .marker:
            attributes = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: style.bodyPointSize, weight: .medium),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        case .file:
            attributes = [
                .font: style.textFont(ofSize: style.bodyPointSize - 1, weight: .medium),
                .foregroundColor: NSColor.labelColor,
            ]
        case .filePlace:
            attributes = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: style.bodyPointSize - 1.5, weight: .regular),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        case .link:
            attributes = [
                .font: style.textFont(ofSize: style.bodyPointSize),
                .foregroundColor: NSColor.linkColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ]
        case .destination:
            attributes = [
                .font: style.textFont(ofSize: style.bodyPointSize),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        case .notice, .noticeName, .noticeAccent, .noticeArrow:
            let color: NSColor = switch run.role {
            case .noticeName:   .labelColor
            case .noticeAccent: TranscriptColors.accent(style.theme)
            case .noticeArrow:  .clear
            default:            TranscriptColors.quoteText
            }
            attributes = [
                .font: style.textFont(ofSize: style.captionPointSize, weight: run.role == .notice ? .light : .regular),
                .foregroundColor: color,
            ]
        }
        if !run.traits.isEmpty, let font = attributes[.font] as? NSFont {
            attributes[.font] = Self.font(font, with: run.traits)
            if run.traits.contains(.strikethrough) {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
        }
        if let fileExtension = run.fileIconExtension,
           let icon = FileExtensionIcon.chipImage(
               forExtension: fileExtension,
               side        : (style.bodyPointSize * 0.95).rounded(),
               leading     : Self.chipPadding
           ) {
            let font = attributes[.font] as? NSFont ?? style.textFont(ofSize: style.bodyPointSize)
            let yOffset = ((font.capHeight - icon.size.height) / 2).rounded()
            let attachment = NSTextAttachment()
            attachment.image = icon
            attachment.bounds = CGRect(origin: CGPoint(x: 0, y: yOffset), size: icon.size)
            attributes[.attachment] = attachment
        }
        if let icon = run.icon, let font = attributes[.font] as? NSFont, let color = attributes[.foregroundColor] as? NSColor {
            let image      = icon.image(side: font.pointSize, trailing: 5, color: color)
            let attachment = NSTextAttachment()
            attachment.image  = image
            attachment.bounds = CGRect(origin: CGPoint(x: 0, y: (font.capHeight - image.size.height) / 2), size: image.size)
            attributes[.attachment] = attachment
        }
        if let spacing = Self.lineSpacing(of: run.role, style) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = spacing
            attributes[.paragraphStyle] = paragraph
        }
        if run.indent > 0 {
            let step = style.indentStep
            let depth = CGFloat(run.indent)
            let paragraph = NSMutableParagraphStyle()
            paragraph.headIndent = depth * step
            paragraph.firstLineHeadIndent = run.hangs ? (depth - 1) * step : depth * step
            paragraph.tabStops = [NSTextTab(textAlignment: .left, location: depth * step)]
            paragraph.lineSpacing = Self.lineSpacing(of: .body, style) ?? 0
            paragraph.paragraphSpacing = (style.bodyPointSize * 0.3).rounded()
            attributes[.paragraphStyle] = paragraph
        }
        return attributes
    }

    /// Room in a chip before its icon.
    private static let chipPadding: CGFloat = 5

    /// An answer has air between its lines. The person's own message, in a bubble, keeps its lines together.
    private static func lineSpacing(
        of role: Role,
        _ style: TranscriptStyle
    ) -> CGFloat? {
        switch role {
        case .body, .marker, .file, .filePlace, .link, .destination, .code: (style.bodyPointSize * 0.25).rounded()
        case .detail, .toolThought:                                         (style.bodyPointSize * 0.2).rounded()
        default:                                                            nil
        }
    }

    private static func font(_ font: NSFont, with traits: Traits) -> NSFont {
        var symbolic = font.fontDescriptor.symbolicTraits
        if traits.contains(.bold) { symbolic.insert(.bold) }
        if traits.contains(.italic) { symbolic.insert(.italic) }
        return NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(symbolic), size: font.pointSize) ?? font
    }
}
#endif
