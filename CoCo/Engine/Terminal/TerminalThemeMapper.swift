import SwiftUI

/// The terminal's colours for each of CoCo's themes, light and dark.
///
/// Each set is the theme's own terminal palette, moved in its own hue only as far as it takes to be read on the ground
/// CoCo gives it: 4.5 to 1, or 3 to 1 for bright black, which shells use for hints. Black itself is left alone: it is a
/// fill. The grounds and accents are those of `Assets.xcassets/Themes`, which the tests hold them to.
nonisolated enum TerminalThemeMapper {

    private struct Inks {

        let foreground: UInt32
        let ground    : UInt32
        let accent    : UInt32
        let normal    : [UInt32]
        let bright    : [UInt32]
    }

    /// How much of the accent a selection has.
    private static let selectionTint = 0.4

    static func palette(
        for theme : CoCoTheme,
        appearance: ColorScheme
    ) -> TerminalThemePalette {
        let inks   = inks(for: theme, appearance: appearance)
        let ansi   = (inks.normal + inks.bright).map(color)
        let ground = color(inks.ground)
        let accent = color(inks.accent)
        let isDark = appearance == .dark
        return TerminalThemePalette(
            foreground   : color(inks.foreground),
            background   : ground,
            cursor       : accent,
            cursorText   : isDark ? ground : color(0xFFFFFF),
            selection    : accent.over(ground, opacity: selectionTint),
            selectionText: isDark ? ansi[15] : ansi[0],
            ansi         : ansi
        )
    }

    private static func color(_ hex: UInt32) -> Color.Resolved {
        Color.Resolved(
            red  : Float(hex >> 16 & 0xFF) / 255,
            green: Float(hex >> 8 & 0xFF) / 255,
            blue : Float(hex & 0xFF) / 255
        )
    }

    private static func inks(
        for theme : CoCoTheme,
        appearance: ColorScheme
    ) -> Inks {
        switch (theme, appearance) {
        case (.graphite, .dark):
            Inks(
                foreground: 0xE6E6EA, ground: 0x050506, accent: 0xA855F7,
                normal: [0x2A2A30, 0xFF7B72, 0x3FB950, 0xD29922, 0x58A6FF, 0xBC8CFF, 0x39C5CF, 0xB1B1BA],
                bright: [0x6E6E78, 0xFFA198, 0x56D364, 0xE3B341, 0x79C0FF, 0xD2A8FF, 0x56D4DD, 0xFFFFFF]
            )
        case (.graphite, _):
            Inks(
                foreground: 0x1F2328, ground: 0xFFFFFF, accent: 0x7C3AED,
                normal: [0x24292F, 0xCF222E, 0x116329, 0x7D4E00, 0x0969DA, 0x8250DF, 0x1B7C83, 0x6E7781],
                bright: [0x57606A, 0xA40E26, 0x1A7F37, 0x633C01, 0x0072EF, 0x8C50F7, 0x2B8095, 0x424A53]
            )
        case (.tokyoNight, .dark):
            Inks(
                foreground: 0xC0CAF5, ground: 0x16161E, accent: 0x7AA2F7,
                normal: [0x2A2F45, 0xF7768E, 0x9ECE6A, 0xE0AF68, 0x7AA2F7, 0xBB9AF7, 0x7DCFFF, 0xA9B1D6],
                bright: [0x58618C, 0xFF899D, 0xB9F27C, 0xFFC777, 0x8DB0FF, 0xC7A9FF, 0xA4DAFF, 0xC0CAF5]
            )
        case (.tokyoNight, _):
            Inks(
                foreground: 0x3053A6, ground: 0xE1E2E7, accent: 0x1560C7,
                normal: [0x343B58, 0xC80941, 0x526D35, 0x7C6037, 0x1561C9, 0x8230EE, 0x006C91, 0x5061A0],
                bright: [0x767FAD, 0xB53737, 0x485E30, 0x6B5230, 0x1560C7, 0x7847BD, 0x005A78, 0x3760BF]
            )
        case (.nord, .dark):
            Inks(
                foreground: 0xD8DEE9, ground: 0x181C26, accent: 0x88C0D0,
                normal: [0x3B4252, 0xC36A72, 0xA3BE8C, 0xEBCB8B, 0x81A1C1, 0xB48EAD, 0x88C0D0, 0xE5E9F0],
                bright: [0x616E88, 0xD08770, 0xB5CEA0, 0xF0D8A0, 0x8FBCDB, 0xC7A4C0, 0x8FBCBB, 0xECEFF4]
            )
        case (.nord, _):
            Inks(
                foreground: 0x2E3440, ground: 0xECEFF4, accent: 0x3B7A8C,
                normal: [0x3B4252, 0xB44953, 0x557541, 0x886700, 0x4E6F97, 0x84627F, 0x387485, 0x4C566A],
                bright: [0x7B88A1, 0xA3454F, 0x4B6B39, 0x7C5E00, 0x41638B, 0x75546F, 0x2B6272, 0x434C5E]
            )
        case (.monokai, .dark):
            Inks(
                foreground: 0xF8F8F2, ground: 0x1E1F1C, accent: 0xF92672,
                normal: [0x3E3D32, 0xF93078, 0xA6E22E, 0xE6DB74, 0x66D9EF, 0xAE81FF, 0xA1EFE4, 0xCFCFC2],
                bright: [0x75715E, 0xFF6A9E, 0xBEEC5E, 0xF0E9A0, 0x8FE4F5, 0xC5A3FF, 0xC0F5EE, 0xF9F8F5]
            )
        case (.monokai, _):
            Inks(
                foreground: 0x272822, ground: 0xFAF9F2, accent: 0xC41E5C,
                normal: [0x272822, 0xC41E5C, 0x5A7A00, 0x9A6700, 0x007BA1, 0x7A4FD0, 0x277F74, 0x75715E],
                bright: [0x8A8672, 0xA3154A, 0x486200, 0x7C5200, 0x006E90, 0x633BB3, 0x1F6F65, 0x49483E]
            )
        case (.gruvbox, .dark):
            Inks(
                foreground: 0xEBDBB2, ground: 0x1D2021, accent: 0xFE8019,
                normal: [0x3C3836, 0xE6554F, 0x98971A, 0xD79921, 0x4B9194, 0xB87091, 0x689D6A, 0xA89984],
                bright: [0x928374, 0xFB4934, 0xB8BB26, 0xFABD2F, 0x83A598, 0xD3869B, 0x8EC07C, 0xEBDBB2]
            )
        case (.gruvbox, _):
            Inks(
                foreground: 0x3C3836, ground: 0xFBF1C7, accent: 0xAF3A03,
                normal: [0x3C3836, 0xCC241D, 0x75700E, 0x966211, 0x3D7679, 0xA65279, 0x417856, 0x776B60],
                bright: [0x928374, 0x9D0006, 0x5F5B0A, 0x8F5A0C, 0x076678, 0x8F3F71, 0x2F6545, 0x504945]
            )
        case (.solarized, .dark):
            Inks(
                foreground: 0x93A1A1, ground: 0x002B36, accent: 0x268BD2,
                normal: [0x0A4351, 0xE56462, 0x859900, 0xB58900, 0x2F93D9, 0xDD629D, 0x2AA198, 0x93A1A1],
                bright: [0x657B83, 0xE96630, 0xA3B800, 0xD9A60A, 0x4FA8E5, 0x8387CD, 0x45C0B6, 0xEEE8D5]
            )
        case (.solarized, _):
            Inks(
                foreground: 0x53676E, ground: 0xFDF6E3, accent: 0x1E6CA4,
                normal: [0x073642, 0xDA2825, 0x697800, 0x8E6C00, 0x2076B3, 0xCF2D7C, 0x217D76, 0x5F737B],
                bright: [0x819294, 0xC44815, 0x5F6D00, 0x8A6800, 0x1E6CA4, 0x6369C0, 0x1C756E, 0x586E75]
            )
        }
    }
}
