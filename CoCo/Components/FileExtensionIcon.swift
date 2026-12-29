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
        case "zig", "cc", "cxx", "hh":
            return Spec(symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangSystems")
        case "asm", "s":
            return Spec(symbolName: "cpu", colorName: "LangSystems")
        case "glsl", "vert", "frag", "wgsl", "hlsl":
            return Spec(symbolName: "cube", colorName: "LangMetal")
        case "java", "scala", "rb", "erl":
            return Spec(symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangPDF")
        case "kt", "kts", "cs", "fs", "php", "ex", "exs":
            return Spec(symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangCSS")
        case "dart", "lua", "clj", "r", "jl", "pl":
            return Spec(symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangGo")
        case "fish":
            return Spec(symbolName: "terminal", colorName: "LangShell")
        case "sql", "prisma":
            return Spec(symbolName: "cylinder", colorName: "LangMarkdown")
        case "graphql", "gql", "proto":
            return Spec(symbolName: "point.3.connected.trianglepath.dotted", colorName: "LangImage")
        case "vue", "svelte", "astro":
            return Spec(symbolName: "chevron.left.forwardslash.chevron.right", colorName: "LangHTML")
        case "ini", "nix", "tf":
            return Spec(symbolName: "gearshape", colorName: "LangYAML")
        case "cmake", "makefile":
            return Spec(symbolName: "hammer", colorName: "LangYAML")
        case "dockerfile":
            return Spec(symbolName: "shippingbox", colorName: "LangTypeScript")
        case "tex":
            return Spec(symbolName: "doc.richtext", colorName: "LangMarkdown")
        default:
            return Spec(symbolName: "doc.text", colorName: "LangDefault")
        }
    }

    /// Whether a name that ends in this is a file's, rather than a web address.
    static func isKnown(_ rawExtension: String) -> Bool {
        let ext = rawExtension.lowercased()
        // These have an icon but are also web domains, as in `example.pl`.
        guard !["cc", "fish", "pl", "tf"].contains(ext) else { return false }

        return ["txt", "log"].contains(ext) || spec(forExtension: ext).colorName != "LangDefault"
    }

    static func fileExtension(from url: URL) -> String {
        let ext = url.pathExtension
        return ext.isEmpty ? "txt" : ext.lowercased()
    }

    static func color(named name: String) -> NSColor {
        NSColor(named: name) ?? .secondaryLabelColor
    }

    /// The icon in a slot of a chip: at its own proportions, `leading` points in from the slot's start.
    static func chipImage(
        forExtension rawExtension: String,
        side   : CGFloat,
        leading: CGFloat
    ) -> NSImage? {
        guard let icon = image(forExtension: rawExtension, pointSize: side) else { return nil }

        let scale = min(1, side / max(icon.size.width, icon.size.height))
        let size  = CGSize(width: icon.size.width * scale, height: icon.size.height * scale)
        let slot  = NSImage(size: CGSize(width: leading + side, height: side), flipped: false) { frame in
            icon.draw(in: CGRect(
                x     : frame.maxX - side / 2 - size.width / 2,
                y     : frame.midY - size.height / 2,
                width : size.width,
                height: size.height
            ))
            return true
        }
        // Its colour follows the appearance, so it is drawn anew each time.
        slot.cacheMode = .never
        return slot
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
