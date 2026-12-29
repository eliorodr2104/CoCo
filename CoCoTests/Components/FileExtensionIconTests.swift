#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@Suite("File extension icon")
struct FileExtensionIconTests {

    /// An ending of each language that has a logo.
    private nonisolated static let languages = [
        "c", "cpp", "m", "rs", "zig", "go", "wgsl", "js", "ts", "jsx", "html", "css", "vue", "svelte", "astro", "py",
        "scala", "rb", "erl", "kt", "cs", "fs", "php", "ex", "dart", "lua", "clj", "r", "jl", "pl", "md", "toml",
        "graphql", "prisma", "dockerfile", "nix", "tf", "cmake",
    ]

    @Test("Each language has a logo of its own, which is in the app and takes a color", arguments: languages)
    func logos(ext: String) throws {
        let spec = FileExtensionIcon.spec(forExtension: ext)
        guard case .logo(let name) = spec.glyph else {
            Issue.record("\(ext) has no logo")
            return
        }
        let logo = try #require(NSImage(named: name))
        #expect(logo.isTemplate && logo.size == CGSize(width: 24, height: 24))
        #expect(NSColor(named: spec.colorName) != nil)
        #expect(Self.languages.filter { FileExtensionIcon.spec(forExtension: $0).glyph == spec.glyph } == [ext])

        let icon = try #require(FileExtensionIcon.image(forExtension: ext, pointSize: 13))
        #expect(icon.size == CGSize(width: 13, height: 13))
        #expect(icon.cacheMode == .never && icon.accessibilityDescription == ext)
        #expect(try #require(FileExtensionIcon.chipImage(forExtension: ext, side: 12, leading: 4)).size == CGSize(width: 16, height: 12))
    }

    @Test("What has no logo has a symbol that exists", arguments: [
        "swift", "metal", "hlsl", "glsl", "asm", "scss", "java", "sh", "zsh", "fish", "tex", "json", "yaml", "sql", "proto",
        "makefile", "ini", "png", "pdf", "csv", "xcodeproj", "",
    ])
    func symbols(ext: String) {
        let spec = FileExtensionIcon.spec(forExtension: ext)
        guard case .symbol(let name) = spec.glyph else {
            Issue.record("\(ext) has a logo")
            return
        }
        #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
        #expect(NSColor(named: spec.colorName) != nil)
        #expect((spec == FileExtensionIcon.spec(forExtension: "")) == ext.isEmpty)
    }

    @Test("Languages that sit side by side are told apart by color")
    func colors() {
        let names = ["swift", "c", "cpp", "m", "rs", "zig", "go", "py", "js", "ts", "jsx", "css", "rb", "lua", "clj", "r", "jl", "pl"]
            .map { FileExtensionIcon.spec(forExtension: $0).colorName }
        #expect(Set(names).count == names.count)
    }

    @Test("A logo is in its color for the appearance, and leaves what is around it alone", arguments: [
        NSAppearance.Name.aqua, .darkAqua,
    ])
    func tint(appearance: NSAppearance.Name) throws {
        // Kotlin's is solid at its left edge, and open at the right.
        let icon = try #require(FileExtensionIcon.image(forExtension: "kt", pointSize: 13))
        let rep  = try #require(Self.bitmap(side: 13))
        var tint : NSColor?
        try #require(NSAppearance(named: appearance)).performAsCurrentDrawingAppearance {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            NSColor.white.setFill()
            NSRect(x: 0, y: 0, width: 13, height: 13).fill()
            icon.draw(in: NSRect(x: 0, y: 0, width: 13, height: 13))
            NSGraphicsContext.restoreGraphicsState()
            tint = NSColor(named: "LangKotlin")?.usingColorSpace(.sRGB)
        }
        let color = try #require(tint)
        let solid = try #require(rep.colorAt(x: 4, y: 13)?.usingColorSpace(.sRGB))
        let open  = try #require(rep.colorAt(x: 24, y: 13)?.usingColorSpace(.sRGB))
        #expect(abs(solid.redComponent - color.redComponent) < 0.03 && abs(solid.blueComponent - color.blueComponent) < 0.03)
        #expect(open.redComponent > 0.97 && open.blueComponent > 0.97)
    }

    @Test("From a symbol to a logo, to another logo, and back, only the new one is left")
    @MainActor
    func swaps() async throws {
        let model = SwapModel()
        let host  = NSHostingView(rootView: SwapView(model: model))
        let window = NSWindow(contentRect: CGRect(x: -6000, y: -6000, width: 40, height: 40), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        window.orderFrontRegardless()

        for ext in ["rs", "toml", "", "swift", "py"] {
            model.icon = FileExtensionIcon.spec(forExtension: ext)
            try await Task.sleep(for: .milliseconds(600))
            let still = SwapModel()
            still.icon = model.icon
            let fresh = NSHostingView(rootView: SwapView(model: still))
            fresh.frame = host.frame
            let (shown, expected) = (try #require(Self.ink(of: host)), try #require(Self.ink(of: fresh)))
            #expect(shown > 0 && abs(shown - expected) < max(expected * 0.05, 1), "\(ext): \(shown), not \(expected)")
        }
    }

    @Test("A name that ends as a web domain does is not taken for a file's", arguments: ["cc", "fish", "pl", "TF"])
    func domains(ext: String) {
        #expect(!FileExtensionIcon.isKnown(ext))
    }

    private static func bitmap(side: Int) -> NSBitmapImageRep? {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side * 2, pixelsHigh: side * 2, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )
        rep?.size = CGSize(width: side, height: side)
        return rep
    }

    /// How much is drawn in the view, in points of full opacity.
    @MainActor
    private static func ink(of view: NSView) -> CGFloat? {
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }

        view.cacheDisplay(in: view.bounds, to: rep)
        var ink: CGFloat = 0
        for x in 0..<rep.pixelsWide {
            for y in 0..<rep.pixelsHigh { ink += rep.colorAt(x: x, y: y)?.alphaComponent ?? 0 }
        }
        return ink * view.bounds.width * view.bounds.height / CGFloat(rep.pixelsWide * rep.pixelsHigh)
    }
}

@MainActor
@Observable
private final class SwapModel {

    var icon = FileExtensionIcon.spec(forExtension: "")
}

/// As the icon of a draft in the file tree is.
private struct SwapView: View {

    let model: SwapModel

    var body: some View {
        LanguageIcon(icon: model.icon, size: 11.5)
            .contentTransition(.symbolEffect(.replace))
            .animation(.snappy(duration: 0.2), value: model.icon)
            .frame(width: 40, height: 40)
    }
}
#endif
