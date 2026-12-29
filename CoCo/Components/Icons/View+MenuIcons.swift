import SwiftUI

extension View {

    /// For the items of a menu. macOS 27 leaves the symbols out unless they are asked for, and draws them in the tint,
    /// which is the theme's accent unless it is set here. `foregroundStyle` does not reach them.
    func menuIcons() -> some View {
        labelStyle(.titleAndIcon).tint(.primary)
    }
}
