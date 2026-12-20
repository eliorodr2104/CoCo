#if os(macOS)
import AppKit

/// A row's prepared text after the content pipeline, with roles instead of fonts/colors so it crosses actors safely.
nonisolated struct PreparedText: Sendable, Hashable {

    enum Role: Sendable, Hashable {
        case body
        case bodyOnAccent
        case caption
        case captionStrong
        case monospaced
        case alert
        case heading(level: Int)
        case code
        case codeOnAccent
        case syntax(CodeToken.Kind)
        case toolCaption
        case toolTitle
        case toolTarget
        case toolPlace
        case toolOutput
        case link
        case destination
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
        case .body, .bodyOnAccent:
            attributes = [
                .font: style.textFont(ofSize: style.bodyPointSize),
                .foregroundColor: NSColor.labelColor,
            ]
        case .caption:
            attributes = [
                .font: style.textFont(ofSize: style.captionPointSize),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        case .captionStrong:
            attributes = [
                .font: style.textFont(ofSize: style.captionPointSize, weight: .bold),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        case .monospaced:
            attributes = [
                .font: style.codeFont(ofSize: style.monospacedPointSize),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        case .alert:
            attributes = [
                .font: style.textFont(ofSize: style.bodyPointSize),
                .foregroundColor: NSColor.systemRed,
            ]
        case .heading(let level):
            attributes = [
                .font: style.textFont(ofSize: style.headingPointSize(level: level), weight: .semibold),
                .foregroundColor: NSColor.labelColor,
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
                .foregroundColor: NSColor.secondaryLabelColor,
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
        case .toolPlace:
            attributes = [
                .font: style.textFont(ofSize: style.toolPointSize - 1),
                .foregroundColor: NSColor.tertiaryLabelColor,
            ]
        case .toolOutput:
            attributes = [
                .font: style.codeFont(ofSize: style.toolPointSize - 1),
                .foregroundColor: NSColor.secondaryLabelColor,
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
        }
        if !run.traits.isEmpty, let font = attributes[.font] as? NSFont {
            attributes[.font] = Self.font(font, with: run.traits)
            if run.traits.contains(.strikethrough) {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
        }
        if let fileExtension = run.fileIconExtension,
           let icon = FileExtensionIcon.image(
               forExtension: fileExtension,
               pointSize   : style.bodyPointSize
           ) {
            let font = attributes[.font] as? NSFont ?? style.textFont(ofSize: style.bodyPointSize)
            let side = (style.bodyPointSize * 1.02).rounded()
            let yOffset = ((font.capHeight - side) / 2).rounded()
            let attachment = NSTextAttachment()
            attachment.image = icon
            attachment.bounds = CGRect(x: 0, y: yOffset, width: side, height: side)
            attributes[.attachment] = attachment
            attributes.removeValue(forKey: .underlineStyle)
        }
        if run.indent > 0 {
            let step = style.indentStep
            let depth = CGFloat(run.indent)
            let paragraph = NSMutableParagraphStyle()
            paragraph.headIndent = depth * step
            paragraph.firstLineHeadIndent = run.hangs ? (depth - 1) * step : depth * step
            paragraph.tabStops = [NSTextTab(textAlignment: .left, location: depth * step)]
            paragraph.paragraphSpacing = 2
            attributes[.paragraphStyle] = paragraph
        }
        return attributes
    }

    private static func font(_ font: NSFont, with traits: Traits) -> NSFont {
        var symbolic = font.fontDescriptor.symbolicTraits
        if traits.contains(.bold) { symbolic.insert(.bold) }
        if traits.contains(.italic) { symbolic.insert(.italic) }
        return NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(symbolic), size: font.pointSize) ?? font
    }
}
#endif
