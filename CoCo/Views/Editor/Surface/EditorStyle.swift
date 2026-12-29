#if os(macOS)
import AppKit
import SwiftUI

/// How the editor is to look: the theme, light or dark, the person's own font, and what they have it show.
nonisolated struct EditorStyle: Sendable, Hashable {

    let theme     : CoCoTheme
    let appearance: ColorScheme
    let typography: EditorTypography
    var preferences = EditorPreferences()

    var palette: EditorPalette { EditorThemeMapper.palette(for: theme, appearance: appearance) }
    var font   : NSFont { typography.font() }

    /// A line is as tall as it is in a block of code in the chat, which is a whole number of points.
    var lineHeight: CGFloat { NSLayoutManager().defaultLineHeight(for: font) + typography.lineSpacing }

    /// What makes it that tall.
    var lineHeightMultiple: CGFloat {
        let font = font
        return lineHeight / (font.ascender - font.descender + font.leading)
    }

    /// Of a button in the accent, and of what is on it.
    @MainActor
    var button: (fill: NSColor, ink: NSColor) {
        var environment = EnvironmentValues()
        environment.colorScheme = appearance

        let colors = theme.prominent(in: appearance)
        return (NSColor(colors.fill.resolve(in: environment)), NSColor(colors.ink.resolve(in: environment)))
    }

    /// Of a quiet button beside the text: clear enough for the ground to come through, with a hairline around it.
    var glass: (fill: NSColor, edge: NSColor, ink: NSColor) {
        var environment = EnvironmentValues()
        environment.colorScheme = appearance

        func ink(_ opacity: Double) -> NSColor { NSColor(Color.primary.opacity(opacity).resolve(in: environment)) }
        return (ink(0.1), ink(0.22), ink(1))
    }
}
#endif
