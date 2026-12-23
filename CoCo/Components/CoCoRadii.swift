import SwiftUI

/// Corner radii for CoCo's concentric supercircle (`.continuous`) design system.
///
/// Nesting rule: `inner = max(minRadius, outer - padding)`, and so `outer = inner + padding`.
///
/// | Shape                     | Use for                                                        |
/// |---------------------------|----------------------------------------------------------------|
/// | Supercircle `.continuous` | cards, containers, code boxes, tiles, popovers, sheets         |
/// | Supercircle `.continuous` | text fields and inputs, the sidebar's search field included     |
/// | `.capsule`                | action buttons (Connect, Continue, Start, Cancel)              |
/// | `.capsule`                | `StatusPill`-style badges                                      |
/// | `.capsule`                | composer send pill                                             |
///
/// Anything that holds other shapes, or takes typed input, is a supercircle so that inner and
/// outer corners nest predictably. Capsules are for small leaf controls.
nonisolated enum CoCoRadii: Sendable {

    static let window : CGFloat = 22
    static let sheet  : CGFloat = 20
    static let card   : CGFloat = 16
    static let tile   : CGFloat = 16
    static let popover: CGFloat = 16
    static let codeBox: CGFloat = 12
    static let control: CGFloat = 10
    static let mini   : CGFloat = 6

    /// Radius of a shape inset by `padding` inside a shape of radius `outer`, never below `min`.
    static func concentric(
        outer  : CGFloat,
        padding: CGFloat,
        min    : CGFloat = 4
    ) -> CGFloat {
        Swift.max(min, outer - padding)
    }

    static func shape(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }

    /// The same shape for a view that draws itself, never rounder than its frame allows.
    static func path(_ frame: CGRect, radius: CGFloat) -> CGPath {
        shape(max(0, min(radius, frame.height / 2, frame.width / 2)))
            .path(in: frame)
            .cgPath
    }
}
