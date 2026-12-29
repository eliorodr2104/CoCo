#if os(macOS)
import AppKit

/// Maps file extensions to the logo of their language, or to an SF Symbol for what has none, and to Asset Catalog colors
/// (`Assets.xcassets/Languages`), adapting automatically to Light and Dark appearances.
///
/// All are one family with Apple's `swift`: a single shape in a single color, without a badge around it, and with about as
/// much ink. A logo that comes in a badge is only what the badge holds, and the `viewBox` of each leaves the more room
/// around it the heavier it is. What is a word too small to read is a symbol instead.
///
/// The logos in `Languages/Logos` are from Simple Icons 16.42.0 (CC0 1.0, https://simpleicons.org), with `LogoCSS`,
/// `LogoDocker` and `LogoPerl` from its 13.21.0, and, for `LogoCSharp`, `LogoJavaScript`, `LogoNixOS`, `LogoObjectiveC`,
/// `LogoPHP`, `LogoR`, `LogoRuby`, `LogoRust`, `LogoVue`, `LogoWebGPU` and `LogoZig`, from Devicon 2.18.0 (MIT,
/// https://devicon.dev). Simple Icons has some logos under licenses of their own: look in its `simple-icons.json` first.
nonisolated enum FileExtensionIcon {

    enum Glyph: Sendable, Hashable {

        /// An SF Symbol.
        case symbol(String)
        /// A template image in the asset catalog.
        case logo(String)

        /// A logo fills its square, where a symbol is somewhat larger than its point size.
        static func logoSide(pointSize: CGFloat) -> CGFloat { (pointSize + 1).rounded() }

        func image(
            pointSize  : CGFloat,
            weight     : NSFont.Weight,
            tint       : NSColor,
            description: String?
        ) -> NSImage? {
            switch self {
            case .symbol(let name):
                return NSImage(systemSymbolName: name, accessibilityDescription: description)?.withSymbolConfiguration(
                    NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
                        .applying(NSImage.SymbolConfiguration(paletteColors: [tint]))
                )
            case .logo(let name):
                let image = NSImage(named: name)?.tinted(tint, side: Self.logoSide(pointSize: pointSize))
                image?.accessibilityDescription = description
                return image
            }
        }
    }

    struct Spec: Sendable, Hashable {

        let glyph    : Glyph
        let colorName: String
    }

    static let folder = Spec(glyph: .symbol("folder"), colorName: "LangFolder")

    static func spec(forExtension rawExtension: String) -> Spec {
        let ext = rawExtension.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        switch ext {
        case "swift":
            return Spec(glyph: .symbol("swift"), colorName: "LangSwift")
        case "metal", "hlsl":
            return Spec(glyph: .symbol("cube"), colorName: "LangMetal")
        case "glsl", "vert", "frag":
            return Spec(glyph: .symbol("cube.transparent"), colorName: "LangMetal")
        case "wgsl":
            return Spec(glyph: .logo("LogoWebGPU"), colorName: "LangMetal")
        case "c", "h":
            return Spec(glyph: .logo("LogoC"), colorName: "LangC")
        case "cpp", "hpp", "cc", "cxx", "hh":
            return Spec(glyph: .logo("LogoCPlusPlus"), colorName: "LangCPlusPlus")
        case "m", "mm":
            return Spec(glyph: .logo("LogoObjectiveC"), colorName: "LangObjectiveC")
        case "rs":
            return Spec(glyph: .logo("LogoRust"), colorName: "LangRust")
        case "zig":
            return Spec(glyph: .logo("LogoZig"), colorName: "LangZig")
        case "go":
            return Spec(glyph: .logo("LogoGo"), colorName: "LangGo")
        case "asm", "s":
            return Spec(glyph: .symbol("cpu"), colorName: "LangSystems")
        case "js", "mjs", "cjs":
            return Spec(glyph: .logo("LogoJavaScript"), colorName: "LangJavaScript")
        case "ts", "tsx":
            return Spec(glyph: .logo("LogoTypeScript"), colorName: "LangTypeScript")
        case "jsx":
            return Spec(glyph: .logo("LogoReact"), colorName: "LangReact")
        case "html", "htm":
            return Spec(glyph: .logo("LogoHTML"), colorName: "LangHTML")
        case "css":
            return Spec(glyph: .logo("LogoCSS"), colorName: "LangCSS")
        case "scss", "sass":
            return Spec(glyph: .symbol("paintbrush.pointed"), colorName: "LangSass")
        case "vue":
            return Spec(glyph: .logo("LogoVue"), colorName: "LangVue")
        case "svelte":
            return Spec(glyph: .logo("LogoSvelte"), colorName: "LangHTML")
        case "astro":
            return Spec(glyph: .logo("LogoAstro"), colorName: "LangHTML")
        case "py":
            return Spec(glyph: .logo("LogoPython"), colorName: "LangPython")
        case "java":
            return Spec(glyph: .symbol("cup.and.saucer"), colorName: "LangJava")
        case "scala":
            return Spec(glyph: .logo("LogoScala"), colorName: "LangScala")
        case "rb":
            return Spec(glyph: .logo("LogoRuby"), colorName: "LangRuby")
        case "erl":
            return Spec(glyph: .logo("LogoErlang"), colorName: "LangErlang")
        case "kt", "kts":
            return Spec(glyph: .logo("LogoKotlin"), colorName: "LangKotlin")
        case "cs":
            return Spec(glyph: .logo("LogoCSharp"), colorName: "LangCSharp")
        case "fs":
            return Spec(glyph: .logo("LogoFSharp"), colorName: "LangCSharp")
        case "php":
            return Spec(glyph: .logo("LogoPHP"), colorName: "LangPHP")
        case "ex", "exs":
            return Spec(glyph: .logo("LogoElixir"), colorName: "LangElixir")
        case "dart":
            return Spec(glyph: .logo("LogoDart"), colorName: "LangDart")
        case "lua":
            return Spec(glyph: .logo("LogoLua"), colorName: "LangLua")
        case "clj":
            return Spec(glyph: .logo("LogoClojure"), colorName: "LangClojure")
        case "r":
            return Spec(glyph: .logo("LogoR"), colorName: "LangR")
        case "jl":
            return Spec(glyph: .logo("LogoJulia"), colorName: "LangJulia")
        case "pl":
            return Spec(glyph: .logo("LogoPerl"), colorName: "LangPerl")
        case "sh", "bash", "zsh", "fish":
            return Spec(glyph: .symbol("terminal"), colorName: "LangShell")
        case "md", "markdown":
            return Spec(glyph: .logo("LogoMarkdown"), colorName: "LangMarkdown")
        case "tex":
            return Spec(glyph: .symbol("x.squareroot"), colorName: "LangMarkdown")
        case "json":
            return Spec(glyph: .symbol("curlybraces"), colorName: "LangJSON")
        case "yaml", "yml":
            return Spec(glyph: .symbol("list.bullet.indent"), colorName: "LangYAML")
        case "toml":
            return Spec(glyph: .logo("LogoTOML"), colorName: "LangTOML")
        case "ini", "plist", "xml":
            return Spec(glyph: .symbol("gearshape"), colorName: "LangYAML")
        case "graphql", "gql":
            return Spec(glyph: .logo("LogoGraphQL"), colorName: "LangGraphQL")
        case "proto":
            return Spec(glyph: .symbol("point.3.connected.trianglepath.dotted"), colorName: "LangImage")
        case "sql":
            return Spec(glyph: .symbol("cylinder"), colorName: "LangSQL")
        case "prisma":
            return Spec(glyph: .logo("LogoPrisma"), colorName: "LangPrisma")
        case "dockerfile":
            return Spec(glyph: .logo("LogoDocker"), colorName: "LangDocker")
        case "nix":
            return Spec(glyph: .logo("LogoNixOS"), colorName: "LangNix")
        case "tf":
            return Spec(glyph: .logo("LogoTerraform"), colorName: "LangTerraform")
        case "cmake":
            return Spec(glyph: .logo("LogoCMake"), colorName: "LangYAML")
        case "makefile":
            return Spec(glyph: .symbol("hammer"), colorName: "LangYAML")
        case "png", "jpg", "jpeg", "gif", "webp", "svg", "heic":
            return Spec(glyph: .symbol("photo"), colorName: "LangImage")
        case "pdf":
            return Spec(glyph: .symbol("doc.text"), colorName: "LangPDF")
        case "csv", "tsv":
            return Spec(glyph: .symbol("tablecells"), colorName: "LangTable")
        case "xcodeproj", "xcworkspace", "xcassets":
            return folder
        default:
            return Spec(glyph: .symbol("doc.text"), colorName: "LangDefault")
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

    /// For AppKit. SwiftUI keeps the colors an `NSImage` is first drawn in: there, `LanguageIcon` follows the appearance.
    static func image(
        forExtension rawExtension: String,
        pointSize   : CGFloat
    ) -> NSImage? {
        let icon = spec(forExtension: rawExtension)
        return icon.glyph.image(
            pointSize  : max(10, pointSize - 1),
            weight     : .medium,
            tint       : color(named: icon.colorName),
            description: rawExtension
        )
    }
}
#endif
