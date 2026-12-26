#if os(macOS)
import CoreGraphics

/// The toolbar over `Details` at a moment of their opening, told by how much of the column is in the window. It begins
/// where the column does, so the chat's own buttons are pushed by the column's edge and never jump ahead of it. The `+`
/// grows out of the glass of the button beside it.
nonisolated struct InspectorToolbarPose: Equatable, Sendable {

    /// Of a round button, the toolbar's own size.
    static let side: CGFloat = 36

    /// Of the glass with both buttons in it.
    static let pillWidth: CGFloat = 74

    /// From the last button to the window's edge.
    static let margin: CGFloat = 8

    /// What the toolbar keeps free beside an item with no glass of its own, short of the room between two with it.
    static let inset: CGFloat = 4

    /// Between the tabs and the glass.
    static let gap: CGFloat = 4

    /// Over how much of the column's way the `+` comes out, once the column has reached the button.
    private static let way: CGFloat = 150

    /// How much of the `+` is out, from 0 to 1.
    let reveal: CGFloat

    /// Of everything, from the column's edge to the last button.
    let width : CGFloat

    /// Of the glass.
    let pill  : CGFloat

    var strip: CGFloat { max(width - pill - Self.gap, 0) }

    init(column: CGFloat) {
        let width = max(column - Self.margin, Self.side)
        let share = min((width - Self.side) / Self.way, 1)
        self.width = width
        reveal     = share * share * (3 - 2 * share)
        pill       = min(Self.side + (Self.pillWidth - Self.side) * reveal, width)
    }
}
#endif
