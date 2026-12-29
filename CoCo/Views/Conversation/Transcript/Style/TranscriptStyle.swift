#if os(macOS)
import AppKit
import CoreGraphics

/// Everything besides content and width that changes how a transcript row measures and draws.
nonisolated struct TranscriptStyle: Sendable, Hashable {

    var bodyPointSize      : CGFloat
    var showsAuthors       : Bool
    var fontFamily         : String?
    var showsTimes         : Bool
    var opensToolSteps     : Bool
    var codeFontFamily     : EditorFontFamily
    var customCodePointSize: CGFloat?
    var codeLineSpacing    : CGFloat
    var usesLigatures      : Bool
    var theme              : CoCoTheme

    init(
        bodyPointSize      : CGFloat = 14,
        showsAuthors       : Bool = false,
        fontFamily         : String? = nil,
        showsTimes         : Bool = true,
        opensToolSteps     : Bool = false,
        codeFontFamily     : EditorFontFamily = .sfMono,
        customCodePointSize: CGFloat? = nil,
        codeLineSpacing    : CGFloat = 0,
        usesLigatures      : Bool = true,
        theme              : CoCoTheme = .graphite
    ) {
        self.bodyPointSize       = max(10, bodyPointSize)
        self.showsAuthors        = showsAuthors
        self.fontFamily          = fontFamily.flatMap { $0.isEmpty ? nil : $0 }
        self.showsTimes          = showsTimes
        self.opensToolSteps      = opensToolSteps
        self.codeFontFamily      = codeFontFamily
        self.customCodePointSize = customCodePointSize.map { max(10, $0) }
        self.codeLineSpacing     = max(0, codeLineSpacing)
        self.usesLigatures       = usesLigatures
        self.theme               = theme
    }

    func textFont(
        ofSize size: CGFloat,
        weight: NSFont.Weight = .regular
    ) -> NSFont {
        guard let fontFamily else {
            return .systemFont(ofSize: size, weight: weight)
        }
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: fontFamily,
            .traits: [NSFontDescriptor.TraitKey.weight: weight.rawValue],
        ])
        return NSFont(descriptor: descriptor, size: size) ?? .systemFont(ofSize: size, weight: weight)
    }

    func codeFont(ofSize size: CGFloat? = nil) -> NSFont {
        codeFontFamily.nsFont(size: size ?? codePointSize, usesLigatures: usesLigatures)
    }

    /// The same code typography, for the SwiftUI views a row hosts.
    var editorTypography: EditorTypography {
        EditorTypography(family: codeFontFamily, size: Int(codePointSize), lineSpacing: codeLineSpacing, usesLigatures: usesLigatures)
    }

    var captionPointSize: CGFloat { max(10, bodyPointSize - 3) }
    var toolPointSize: CGFloat { max(10, bodyPointSize - 2) }
    var quotePointSize: CGFloat { max(10, bodyPointSize - 2) }
    var captionLineHeight: CGFloat { (captionPointSize * 1.35).rounded(.up) }
    var codePointSize: CGFloat { customCodePointSize ?? max(10, bodyPointSize - 1) }
    var indentStep: CGFloat { (bodyPointSize * 1.6).rounded() }

    func headingPointSize(level: Int) -> CGFloat {
        switch level {
        case 1: (bodyPointSize * 1.45).rounded()
        case 2: (bodyPointSize * 1.25).rounded()
        case 3: (bodyPointSize * 1.1).rounded()
        default: bodyPointSize
        }
    }

    static let bodyPointSizes: [CGFloat] = [14, 15, 16, 18, 20, 22, 24]
    static let actualSize = TranscriptStyle(bodyPointSize: 14)

    var bigger: TranscriptStyle? {
        Self.bodyPointSizes.first { $0 > bodyPointSize }.map(resized(to:))
    }

    var smaller: TranscriptStyle? {
        Self.bodyPointSizes.last { $0 < bodyPointSize }.map(resized(to:))
    }

    private func resized(to bodyPointSize: CGFloat) -> TranscriptStyle {
        var style = self
        style.bodyPointSize = bodyPointSize
        return style
    }
}
#endif
