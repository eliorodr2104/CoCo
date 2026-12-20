#if os(macOS)
import SwiftUI

/// ComposerDropletShape outlines a composer popup's glass, from a drop at the bottom centre of
/// the popup's rect to the full popup box.
///
/// The popup's content keeps its final layout throughout; only this outline grows and shrinks,
/// so the content never slides while it fades in or out. At `openness` 0 the outline is a
/// `dropWidth` by `dropHeight` drop whose bottom sits `dropLift` below the rect's bottom edge
/// (negative is above); at 1 it is the rect with `cornerRadius` corners. Only `openness` is
/// animatable: the drop's own values change frame by frame with the rise that drives them.
nonisolated struct ComposerDropletShape: InsettableShape {

    var openness    : CGFloat
    var dropWidth   : CGFloat
    var dropHeight  : CGFloat
    var dropLift    : CGFloat
    var cornerRadius: CGFloat
    var inset       : CGFloat = 0

    var animatableData: CGFloat {
        get { openness }
        set { openness = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let box  = rect.insetBy(dx: inset, dy: inset)
        let drop = CGRect(
            x     : rect.midX - dropWidth / 2,
            y     : rect.maxY + dropLift - dropHeight,
            width : dropWidth,
            height: dropHeight
        )
        .insetBy(dx: inset, dy: inset)
        let shape = CGRect(
            x     : drop.minX + (box.minX - drop.minX) * openness,
            y     : drop.minY + (box.minY - drop.minY) * openness,
            width : drop.width + (box.width - drop.width) * openness,
            height: drop.height + (box.height - drop.height) * openness
        )
        let roundness = min(drop.width, drop.height) / 2
        let radius    = roundness + (max(cornerRadius - inset, 0) - roundness) * openness

        guard shape.width > 0, shape.height > 0 else { return Path() }

        return Path(
            roundedRect : shape,
            cornerRadius: min(radius, min(shape.width, shape.height) / 2),
            style       : openness > 0 ? .continuous : .circular
        )
    }

    func inset(by amount: CGFloat) -> Self {
        var shape = self
        shape.inset += amount
        return shape
    }
}
#endif
