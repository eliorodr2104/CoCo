#if os(macOS)
import CoreGraphics
import SwiftUI

/// Live editor/code typography settings synced from onboarding preferences.
nonisolated struct EditorTypography: Sendable, Hashable {

    var family     : EditorFontFamily = .sfMono
    var size       : Int = 13
    var lineSpacing: CGFloat = 2

    static let `default` = EditorTypography()

    /// Of the lines of a diff, a little smaller than other code.
    var diffPointSize: CGFloat { CGFloat(max(10, size - 1)) }
}

extension EnvironmentValues {

    @Entry var editorTypography: EditorTypography = .default
}
#endif
