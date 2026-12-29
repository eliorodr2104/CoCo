#if os(macOS)
import SwiftUI

/// The room the lines of a file have on the diff's glass, which opens and closes over them. They are as high as they
/// are all along, and only cut.
struct DiffFold: ViewModifier, Animatable {

    var room  : CGFloat
    /// Which end of the lines stays with the room's as it changes.
    let anchor: VerticalAlignment

    var animatableData: CGFloat {
        get { room }
        set { room = newValue }
    }

    func body(content: Content) -> some View {
        content
            // Turned back on its way, it can go a little too far.
            .frame(height: max(room, 0), alignment: Alignment(horizontal: .center, vertical: anchor))
            .clipped()
            // Nor pressed where they are cut: the files under them would not be reached.
            .contentShape(Rectangle())
    }
}
#endif
