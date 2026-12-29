import CoreGraphics

/// Where a row of a tree is and what it grows from, down from the tree's top: what a light needs to go from the one
/// to the other.
nonisolated struct TreePlace: Equatable {

    /// The middle of the ring its branch comes from, and the ring's radius.
    let fork  : CGFloat
    let radius: CGFloat
    /// The middle of the row; nil for one that is put away in what it grows from.
    let row   : CGFloat?
}
