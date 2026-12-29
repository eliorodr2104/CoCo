#if os(macOS)
import AppKit
import SwiftUI

/// The font of all code, in the editor and in chats, as it is set now.
nonisolated struct EditorTypography: Sendable, Hashable {

    var family       : EditorFontFamily = .sfMono
    var size         : Int = 13
    var lineSpacing  : CGFloat = 2
    var usesLigatures: Bool = true

    static let `default` = EditorTypography()

    /// At its own size, or at another where code is smaller.
    func font(size: CGFloat? = nil) -> NSFont {
        family.nsFont(size: size ?? CGFloat(self.size), usesLigatures: usesLigatures)
    }

    /// Of the lines of a diff, a little smaller than other code.
    var diffPointSize: CGFloat { CGFloat(max(10, size - 1)) }
}

extension EnvironmentValues {

    @Entry var editorTypography: EditorTypography = .default
}
#endif
