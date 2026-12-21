#if os(macOS)
import AppKit

/// Shared metrics, display names, and SF Symbol specs for Xcode-style code boxes used across both
/// agent Markdown code blocks and error terminal recovery command boxes.
/// All tint colors come from `Assets.xcassets/Languages` so Light and Dark adapt automatically.
nonisolated enum CodeLanguageStyle {

    struct Spec: Sendable, Hashable {

        let displayName: String
        let symbolName : String
        let colorName  : String
        let isShell    : Bool
    }

    static let cornerRadius          : CGFloat = CoCoRadii.codeBox
    static let headerHeight          : CGFloat = 30
    static let gutterWidth           : CGFloat = 30
    static let codeHorizontalPadding : CGFloat = 11
    static let codeVerticalPadding   : CGFloat = 9
    static let copyPillSize          = CGSize(width: 62, height: 20)

    static func spec(for rawLanguage: String?) -> Spec {
        let normalized = rawLanguage?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""

        switch normalized {
        case "swift":
            return Spec(displayName: "Swift", symbolName: "swift", colorName: "LangSwift", isShell: false)
        case "bash", "sh", "zsh", "shell":
            return Spec(displayName: normalized == "sh" ? "sh" : normalized == "zsh" ? "zsh" : "bash", symbolName: "terminal", colorName: "LangShell", isShell: true)
        case "python", "py":
            return Spec(displayName: "Python", symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangPython", isShell: false)
        case "javascript", "js", "mjs", "cjs":
            return Spec(displayName: "JavaScript", symbolName: "curlybraces", colorName: "LangJavaScript", isShell: false)
        case "typescript", "ts", "tsx", "jsx":
            return Spec(displayName: "TypeScript", symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangTypeScript", isShell: false)
        case "json":
            return Spec(displayName: "JSON", symbolName: "curlybraces", colorName: "LangJSON", isShell: false)
        case "yaml", "yml":
            return Spec(displayName: "YAML", symbolName: "gearshape", colorName: "LangYAML", isShell: false)
        case "html", "htm":
            return Spec(displayName: "HTML", symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangHTML", isShell: false)
        case "css", "scss", "sass":
            return Spec(displayName: "CSS", symbolName: "paintbrush", colorName: "LangCSS", isShell: false)
        case "metal":
            return Spec(displayName: "Metal", symbolName: "cube", colorName: "LangMetal", isShell: false)
        case "md", "markdown":
            return Spec(displayName: "Markdown", symbolName: "doc.richtext", colorName: "LangMarkdown", isShell: false)
        case "rust", "rs":
            return Spec(displayName: "Rust", symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangSystems", isShell: false)
        case "go":
            return Spec(displayName: "Go", symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangGo", isShell: false)
        case "c", "h":
            return Spec(displayName: "C", symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangSystems", isShell: false)
        case "cpp", "cc", "cxx", "hpp":
            return Spec(displayName: "C++", symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangSystems", isShell: false)
        case "sql":
            return Spec(displayName: "SQL", symbolName: "cylinder", colorName: "LangMarkdown", isShell: false)
        case "":
            return Spec(displayName: "Code", symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangDefault", isShell: false)
        default:
            let fallback = FileExtensionIcon.spec(forExtension: normalized)
            return Spec(
                displayName: rawLanguage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Code",
                symbolName : fallback.symbolName,
                colorName  : fallback.colorName,
                isShell    : false
            )
        }
    }

    static func iconColor(for rawLanguage: String?) -> NSColor {
        FileExtensionIcon.color(named: spec(for: rawLanguage).colorName)
    }

    static func image(
        for rawLanguage: String?,
        pointSize      : CGFloat
    ) -> NSImage? {
        let iconSpec = spec(for: rawLanguage)
        let color    = iconColor(for: rawLanguage)
        let config   = NSImage.SymbolConfiguration(
            pointSize: max(10, pointSize),
            weight   : .semibold
        ).applying(
            NSImage.SymbolConfiguration(paletteColors: [color])
        )
        return NSImage(
            systemSymbolName        : iconSpec.symbolName,
            accessibilityDescription: iconSpec.displayName
        )?.withSymbolConfiguration(config)
    }

    /// Line numbers are the code's own face, a point smaller.
    static func gutterFont(_ codeFont: NSFont) -> NSFont {
        NSFont(descriptor: codeFont.fontDescriptor, size: max(10, codeFont.pointSize - 1)) ?? codeFont
    }

    /// Highlights code or shell commands using CoCo's `CodeTokenizer` plus lightweight executable
    /// and `--flag` coloring when the language is a shell grammar.
    static func highlighted(
        _ code  : String,
        language: String?,
        font    : NSFont
    ) -> AttributedString {
        let styleSpec = spec(for: language)
        let base = NSMutableAttributedString(
            string    : code,
            attributes: [
                .font           : font,
                .foregroundColor: NSColor.labelColor,
            ]
        )

        let nsString = code as NSString
        if styleSpec.isShell {
            if let firstSpace = code.firstIndex(where: \.isWhitespace) {
                let leadLength = (String(code[..<firstSpace]) as NSString).length
                if leadLength > 0 {
                    base.addAttribute(
                        .foregroundColor,
                        value: TranscriptColors.syntax(.keyword),
                        range: NSRange(location: 0, length: leadLength)
                    )
                }
            } else if nsString.length > 0 {
                base.addAttribute(
                    .foregroundColor,
                    value: TranscriptColors.syntax(.keyword),
                    range: NSRange(location: 0, length: nsString.length)
                )
            }

            var cursor = 0
            let parts = code.split(separator: " ", omittingEmptySubsequences: false)
            for (index, part) in parts.enumerated() {
                let utf16Length = (String(part) as NSString).length
                if index > 0, part.hasPrefix("-"), utf16Length > 1 {
                    base.addAttribute(
                        .foregroundColor,
                        value: TranscriptColors.syntax(.type),
                        range: NSRange(location: cursor, length: utf16Length)
                    )
                }
                cursor += utf16Length + 1
            }
        }

        for token in CodeTokenizer.tokens(in: code, language: language) {
            guard NSMaxRange(token.range) <= nsString.length else { continue }
            base.addAttribute(
                .foregroundColor,
                value: TranscriptColors.syntax(token.kind),
                range: token.range
            )
        }

        return AttributedString(base)
    }
}
#endif
