#if os(macOS)
import AppKit

/// Maps file extensions to crisp SF Symbols and Asset Catalog colors (`Assets.xcassets/Languages`)
/// for linked file chips, adapting automatically to Light and Dark appearances.
nonisolated enum FileExtensionIcon {

    struct Spec: Sendable, Hashable {

        let symbolName: String
        let colorName : String
    }

    static func spec(forExtension rawExtension: String) -> Spec {
        let ext = rawExtension.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        switch ext {
        case "swift":
            return Spec(symbolName: "swift", colorName: "LangSwift")
        case "metal":
            return Spec(symbolName: "cube", colorName: "LangMetal")
        case "md", "markdown":
            return Spec(symbolName: "doc.richtext", colorName: "LangMarkdown")
        case "json":
            return Spec(symbolName: "curlybraces", colorName: "LangJSON")
        case "yaml", "yml", "toml", "plist", "xml":
            return Spec(symbolName: "gearshape", colorName: "LangYAML")
        case "html", "htm":
            return Spec(symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangHTML")
        case "css", "scss", "sass":
            return Spec(symbolName: "paintbrush", colorName: "LangCSS")
        case "js", "mjs", "cjs":
            return Spec(symbolName: "curlybraces", colorName: "LangJavaScript")
        case "ts", "tsx", "jsx":
            return Spec(symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangTypeScript")
        case "py":
            return Spec(symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangPython")
        case "rs", "go", "c", "h", "cpp", "hpp", "m", "mm":
            return Spec(symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangSystems")
        case "sh", "zsh", "bash":
            return Spec(symbolName: "terminal", colorName: "LangShell")
        case "png", "jpg", "jpeg", "gif", "webp", "svg", "heic":
            return Spec(symbolName: "photo", colorName: "LangImage")
        case "pdf":
            return Spec(symbolName: "doc.text", colorName: "LangPDF")
        case "csv", "tsv":
            return Spec(symbolName: "tablecells", colorName: "LangTable")
        case "xcodeproj", "xcworkspace", "xcassets":
            return Spec(symbolName: "folder", colorName: "LangFolder")
        default:
            return Spec(symbolName: "doc.text", colorName: "LangDefault")
        }
    }

    static func fileExtension(from url: URL) -> String {
        let ext = url.pathExtension
        return ext.isEmpty ? "txt" : ext.lowercased()
    }

    static func color(named name: String) -> NSColor {
        NSColor(named: name) ?? .secondaryLabelColor
    }

    static func image(
        forExtension rawExtension: String,
        pointSize   : CGFloat
    ) -> NSImage? {
        let iconSpec = spec(forExtension: rawExtension)
        let tint     = color(named: iconSpec.colorName)
        let config   = NSImage.SymbolConfiguration(
            pointSize: max(10, pointSize - 1),
            weight   : .medium
        ).applying(
            NSImage.SymbolConfiguration(paletteColors: [tint])
        )
        return NSImage(
            systemSymbolName        : iconSpec.symbolName,
            accessibilityDescription: rawExtension
        )?.withSymbolConfiguration(config)
    }
}
#endif
