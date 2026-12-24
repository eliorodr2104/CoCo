#if DEBUG && os(macOS)
import SwiftUI

/// A rounded outline at a place of its own, wherever its view is: the view keeps the panel's layout from the start,
/// and only this moves.
nonisolated struct PrototypeGlassOutline: InsettableShape {

    /// Against the view's top left.
    let frame : CGRect
    let radius: CGFloat
    var inset : CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let box = frame.offsetBy(dx: rect.minX, dy: rect.minY).insetBy(dx: inset, dy: inset)
        guard box.width > 0, box.height > 0 else { return Path() }

        return Path(
            roundedRect : box,
            cornerRadius: min(max(radius - inset, 0), min(box.width, box.height) / 2),
            style       : .continuous
        )
    }

    func inset(by amount: CGFloat) -> Self {
        var shape = self
        shape.inset += amount
        return shape
    }
}
#endif
