import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Terminal font")
struct TerminalFontResolverTests {

    /// The icons `lsd` and `eza` put before a folder and a file, and one from beyond the first plane.
    private let icons = "\u{F115}\u{F07B}\u{E7A8}\u{F0219}"

    /// The fonts CoreText draws `text` with, as SwiftTerm has it do.
    private func fonts(for text: String, in font: NSFont) -> [String] {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        return (CTLineGetGlyphRuns(line) as? [CTRun] ?? []).compactMap {
            (CTRunGetAttributes($0) as NSDictionary)[NSAttributedString.Key.font.rawValue] as? NSFont
        }.map { $0.familyName ?? $0.fontName }
    }

    @Test("The icons as wide as a letter come first, whatever the order they are installed in")
    func order() {
        let families = [
            "Menlo", "JetBrainsMonoNL Nerd Font Propo", "JetBrainsMonoNL Nerd Font", "JetBrainsMonoNL Nerd Font Mono",
            "Hack Nerd Font Mono", "JetBrainsMono Nerd Font Mono", "Symbols Nerd Font Mono",
        ]
        #expect(TerminalFontResolver.iconFamily(in: families) == "Symbols Nerd Font Mono")
        #expect(TerminalFontResolver.iconFamily(in: Array(families.dropLast())) == "JetBrainsMono Nerd Font Mono")
        #expect(TerminalFontResolver.iconFamily(in: Array(families.dropLast(2))) == "Hack Nerd Font Mono")
        #expect(TerminalFontResolver.iconFamily(in: Array(families.prefix(3).reversed())) == "JetBrainsMonoNL Nerd Font")
        #expect(TerminalFontResolver.iconFamily(in: Array(families.prefix(2))) == "JetBrainsMonoNL Nerd Font Propo")
        #expect(TerminalFontResolver.iconFamily(in: ["Menlo", "SF Mono"]) == nil)
    }

    @Test("Without a Nerd Font the terminal keeps the system's font, and one that is not there does no harm")
    func none() {
        #expect(TerminalFontResolver.font(families: []) == .monospacedSystemFont(ofSize: TerminalFontResolver.size, weight: .regular))
        let gone = TerminalFontResolver.font(families: ["Nowhere Nerd Font Mono"])
        #expect(gone.isFixedPitch)
        #expect(fonts(for: "ls", in: gone) == ["Menlo"])
    }

    @Test("With one installed, it draws the icons in every style, and only them")
    func icon() throws {
        let families = CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? []
        guard let family = TerminalFontResolver.iconFamily(in: families) else { return }

        let font = TerminalFontResolver.installed
        // The styles SwiftTerm makes of it.
        for traits in [[], .boldFontMask, .italicFontMask, [.boldFontMask, .italicFontMask]] as [NSFontTraitMask] {
            let styled = NSFontManager.shared.convert(font, toHaveTrait: traits)
            #expect(Set(fonts(for: icons, in: styled)) == [family], "\(traits)")
            #expect(fonts(for: "ls -l", in: styled) == ["Menlo"], "\(traits)")
        }
    }
}
